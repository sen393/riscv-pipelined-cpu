class uart_boundary_test extends uart_subsys_base_test;

    `uvm_component_utils(uart_boundary_test)

    virtual uart_boundary_if boundary_vif;

    // --------------------------------------------------------
    // Constructor
    // --------------------------------------------------------

    function new(
        string name = "uart_boundary_test",
        uvm_component parent = null
    );
        super.new(name, parent);
    endfunction

    // --------------------------------------------------------
    // Build phase
    // --------------------------------------------------------

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);

        if (!uvm_config_db#(virtual uart_boundary_if)::get(
            this, "", "boundary_vif", boundary_vif
        )) begin
            `uvm_fatal("UART_BOUNDARY_TEST",
                "Boundary interface not found")
        end

    endfunction

    // --------------------------------------------------------
    // Write ERROR_CLEAR
    // --------------------------------------------------------

    task clear_error(logic [31:0] mask);

        mem_bus_item tr;

        bus_access(
            env.scoreboard.uart_base_addr + 32'hC,
            1'b1,
            mask,
            4'b0001,
            tr
        );

        if (tr.reset_aborted || tr.rsp_err !== 1'b0) begin

            `uvm_fatal("UART_BOUNDARY_TEST",
                "ERROR_CLEAR transaction failed")

        end

    endtask

    // --------------------------------------------------------
    // Test scenario
    // --------------------------------------------------------

    virtual task run_scenario();

        int unsigned depth;

        uart_item serial_tr;

        depth = env.scoreboard.fifo_depth;

        // ----------------------------------------------------
        // 1. Fill RX FIFO
        // ----------------------------------------------------

        for (int i = 0; i < depth; i++) begin

            send_valid_frame(get_payload(i));

        end

        check_rx_status(32'h0000_0022);

        // ----------------------------------------------------
        // 2. Simultaneous enqueue and dequeue while full
        // ----------------------------------------------------

        env.scoreboard.arm_rx_exchange();

        fork

            begin

                send_valid_frame(8'hD5);

            end

            begin

                wait (boundary_vif.rx_valid === 1'b1);

                read_rx_byte(get_payload(0));

            end

        join

        // FIFO remains full, without overrun
        check_rx_status(32'h0000_0022);

        // ----------------------------------------------------
        // 3. RX overrun and software clear collision
        // ----------------------------------------------------

        fork

            begin

                send_valid_frame(8'hE7);

            end

            begin

                wait (boundary_vif.rx_valid === 1'b1);

                clear_error(32'h0000_0004);

            end

        join

        // New overrun must take priority over clear
        check_rx_status(32'h0000_0026);

        // ----------------------------------------------------
        // 4. Framing error and software clear collision
        // ----------------------------------------------------

        fork

            begin

                send_uart_frame(
                    8'hA5,
                    serial_tr,
                    UART_FRAME_BAD_STOP
                );

            end

            begin

                wait (boundary_vif.frame_error === 1'b1);

                clear_error(32'h0000_0008);

            end

        join

        // Both errors must now be set
        check_rx_status(32'h0000_002E);

        // ----------------------------------------------------
        // 5. Clear errors normally
        // ----------------------------------------------------

        clear_error(32'h0000_000C);

        check_rx_status(32'h0000_0022);

        // ----------------------------------------------------
        // 6. Check FIFO contents
        // ----------------------------------------------------

        // Oldest byte was removed during exchange
        for (int i = 1; i < depth; i++) begin

            read_rx_byte(get_payload(i));

        end

        // Simultaneously enqueued byte must have been retained
        read_rx_byte(8'hD5);

        // Overrun and malformed frames must have been discarded
        check_rx_empty();

        check_rx_status(32'h0000_0000);

        `uvm_info("UART_BOUNDARY_TEST",
            "UART boundary test scenario complete",
            UVM_LOW)

    endtask

endclass

