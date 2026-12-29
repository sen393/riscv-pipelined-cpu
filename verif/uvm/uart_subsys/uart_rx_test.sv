class uart_rx_test extends uart_subsys_base_test;

    `uvm_component_utils(uart_rx_test)

    // --------------------------------------------------------
    // Constructor
    // --------------------------------------------------------

    function new(
        string name = "uart_rx_test",
        uvm_component parent = null
    );
        super.new(name, parent);
    endfunction

    // --------------------------------------------------------
    // Send valid UART frame
    // --------------------------------------------------------

    task send_valid_frame(
        logic [7:0] data,
        int unsigned start_delay_ps = 0
    );

        uart_item tr;

        send_uart_frame(
            data,
            tr,
            UART_FRAME_VALID,
            start_delay_ps
        );

        if (tr.reset_aborted) begin

            `uvm_fatal("UART_RX_TEST",
                "UART frame unexpectedly aborted")

        end

    endtask

    // --------------------------------------------------------
    // Read and check RXDATA
    // --------------------------------------------------------

    task read_rx_byte(logic [7:0] expected_data);

        mem_bus_item tr;

        bus_access(
            env.scoreboard.uart_base_addr + 32'h8,
            1'b0,
            '0,
            '0,
            tr
        );

        if (tr.reset_aborted || tr.rsp_err !== 1'b0) begin

            `uvm_fatal("UART_RX_TEST",
                "RXDATA read failed")

        end

        if (tr.rdata !== {24'b0, expected_data}) begin

            `uvm_error("UART_RX_TEST",
                $sformatf(
                    "RX mismatch: expected=0x%02h actual=0x%08h",
                    expected_data,
                    tr.rdata
                ))

        end

    endtask

    // --------------------------------------------------------
    // Check RX-related STATUS bits
    // --------------------------------------------------------

    task check_rx_status(logic [31:0] expected);

        logic [31:0] status;

        read_status(status);

        if ((status & 32'h0000_002E) !== expected) begin

            `uvm_error("UART_RX_TEST",
                $sformatf(
                    "RX STATUS mismatch: expected=0x%08h actual=0x%08h",
                    expected,
                    status & 32'h0000_002E
                ))

        end

    endtask

    // --------------------------------------------------------
    // Test scenario
    // --------------------------------------------------------

    virtual task run_scenario();

        mem_bus_item tr;

        int unsigned depth;

        depth = env.scoreboard.fifo_depth;

        // ----------------------------------------------------
        // 1. Verify initial RX state
        // ----------------------------------------------------

        check_rx_status(32'h0000_0000);

        // ----------------------------------------------------
        // 2. Receive a single asynchronous frame
        // ----------------------------------------------------

        send_valid_frame(8'h55, 7137);

        check_rx_status(32'h0000_0002);

        read_rx_byte(8'h55);

        check_rx_status(32'h0000_0000);

        // ----------------------------------------------------
        // 3. Fill RX FIFO with consecutive frames
        // ----------------------------------------------------

        for (int i = 0; i < depth; i++) begin

            send_valid_frame(get_payload(i));

        end

        check_rx_status(32'h0000_0022);

        // ----------------------------------------------------
        // 4. Drain FIFO and check ordering
        // ----------------------------------------------------

        for (int i = 0; i < depth; i++) begin

            read_rx_byte(get_payload(i));

            if (i < depth - 1)
                check_rx_status(32'h0000_0002);
            else
                check_rx_status(32'h0000_0000);

        end

        // ----------------------------------------------------
        // 5. Verify empty RXDATA read error
        // ----------------------------------------------------

        bus_access(
            env.scoreboard.uart_base_addr + 32'h8,
            1'b0,
            '0,
            '0,
            tr
        );

        if (tr.reset_aborted || tr.rsp_err !== 1'b1) begin

            `uvm_error("UART_RX_TEST",
                "Empty RXDATA read did not return bus error")

        end

        check_rx_status(32'h0000_0000);

        `uvm_info("UART_RX_TEST",
            "RX test scenario complete",
            UVM_LOW)

    endtask

endclass

