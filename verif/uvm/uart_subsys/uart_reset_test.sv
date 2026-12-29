class uart_reset_test extends uart_subsys_base_test;

    `uvm_component_utils(uart_reset_test)

    // --------------------------------------------------------
    // Constructor
    // --------------------------------------------------------

    function new(
        string name = "uart_reset_test",
        uvm_component parent = null
    );
        super.new(name, parent);
    endfunction

    // --------------------------------------------------------
    // Check peripheral state after reset
    // --------------------------------------------------------

    task check_reset_state();

        logic [31:0] status;

        read_status(status);

        if (status !== 32'h0000_0011) begin

            `uvm_error("UART_RESET_TEST",
                $sformatf(
                    "Incorrect post-reset STATUS: 0x%08h",
                    status
                ))

        end

        check_rx_empty();

    endtask

    // --------------------------------------------------------
    // Test scenario
    // --------------------------------------------------------

    virtual task run_scenario();

        mem_bus_item bus_tr;
        uart_item serial_tr;

        logic [31:0] uart_base;
        logic [31:0] bram_base;
        logic [31:0] status;

        int unsigned depth;

        realtime bit_period;

        uart_base = env.scoreboard.uart_base_addr;
        bram_base = env.scoreboard.bram_base_addr;
        depth     = env.scoreboard.fifo_depth;

        bit_period = 1s / real'(env.serial_agent.baud_rate);

        // ----------------------------------------------------
        // 1. Create framing error
        // ----------------------------------------------------

        send_uart_frame(
            8'hA5,
            serial_tr,
            UART_FRAME_BAD_STOP
        );

        // ----------------------------------------------------
        // 2. Fill RX FIFO and generate overrun
        // ----------------------------------------------------

        for (int i = 0; i < depth + 1; i++) begin

            send_valid_frame(get_payload(i));

        end

        // RX full, data available, both errors set
        check_rx_status(32'h0000_002E);

        // ----------------------------------------------------
        // 3. Fill TX FIFO
        // ----------------------------------------------------

        for (int i = 0; i < depth + 1; i++) begin

            write_tx_byte(get_payload(i));

        end

        read_status(status);

        if ((status & 32'h0000_0051) !==
                       32'h0000_0040) begin

            `uvm_fatal("UART_RESET_TEST",
                "TX FIFO did not become full")

        end

        // ----------------------------------------------------
        // 4. Reset during stalled TXDATA write
        // ----------------------------------------------------

        fork

            begin

                bus_access(
                    uart_base,
                    1'b1,
                    32'h0000_00D5,
                    4'b0001,
                    bus_tr
                );

            end

            begin

                // Wait for a stalled request
                do begin

                    @(posedge env.bus_agent.vif.clk);

                end while (!(env.bus_agent.vif.req_valid === 1'b1 &&
                             env.bus_agent.vif.req_ready === 1'b0));

                apply_reset();

            end

        join

        if (!bus_tr.reset_aborted) begin

            `uvm_error("UART_RESET_TEST",
                "Stalled bus request was not aborted")

        end

        check_reset_state();

        // Ensure queued TX data is not transmitted after reset
        #(11.0 * bit_period);

        check_reset_state();

        // ----------------------------------------------------
        // 5. Reset during active RX frame
        // ----------------------------------------------------

        fork

            begin

                send_uart_frame(
                    8'hA5,
                    serial_tr
                );

            end

            begin

                // Interrupt the frame before its stop bit
                #(3.0 * bit_period);

                apply_reset();

            end

        join

        if (!serial_tr.reset_aborted) begin

            `uvm_error("UART_RESET_TEST",
                "Active UART frame was not aborted")

        end

        check_reset_state();

        // ----------------------------------------------------
        // 6. Reset after accepted BRAM write
        // ----------------------------------------------------

        fork

            begin

                bus_access(
                    bram_base,
                    1'b1,
                    32'hCAFE_BABE,
                    4'b1111,
                    bus_tr,
                    64
                );

            end

            begin

                // Response implies request was accepted
                wait (env.bus_agent.vif.rsp_valid === 1'b1);

                apply_reset();

            end

        join

        if (!bus_tr.reset_aborted) begin

            `uvm_error("UART_RESET_TEST",
                "Pending BRAM response was not aborted")

        end

        check_reset_state();

        // ----------------------------------------------------
        // 7. Verify BRAM contents persist across reset
        // ----------------------------------------------------

        bus_access(
            bram_base,
            1'b0,
            '0,
            '0,
            bus_tr
        );

        if (bus_tr.reset_aborted ||
            bus_tr.rsp_err !== 1'b0 ||
            bus_tr.rdata !== 32'hCAFE_BABE) begin

            `uvm_error("UART_RESET_TEST",
                "BRAM contents did not survive reset")

        end

        // ----------------------------------------------------
        // 8. Verify UART recovery
        // ----------------------------------------------------

        send_valid_frame(8'hAB);
        read_rx_byte(8'hAB);

        write_tx_byte(8'hCD);
        wait_tx_idle();

        #(bit_period);

        check_reset_state();

        `uvm_info("UART_RESET_TEST",
            "Reset test scenario complete",
            UVM_LOW)

    endtask

endclass

