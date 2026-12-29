class uart_error_test extends uart_subsys_base_test;

    `uvm_component_utils(uart_error_test)

    // --------------------------------------------------------
    // Constructor
    // --------------------------------------------------------

    function new(
        string name = "uart_error_test",
        uvm_component parent = null
    );
        super.new(name, parent);
    endfunction

    // --------------------------------------------------------
    // Send malformed UART frame
    // --------------------------------------------------------

    task send_malformed_frame(
        uart_frame_kind_e frame_kind,
        logic [7:0] data = 8'hA5
    );

        uart_item tr;

        send_uart_frame(
            data,
            tr,
            frame_kind
        );

        if (tr.reset_aborted) begin

            `uvm_fatal("UART_ERROR_TEST",
                "Malformed frame unexpectedly aborted")

        end

    endtask

    // --------------------------------------------------------
    // Verify RX FIFO is empty
    // --------------------------------------------------------

    task check_rx_empty();

        mem_bus_item tr;

        bus_access(
            env.scoreboard.uart_base_addr + 32'h8,
            1'b0,
            '0,
            '0,
            tr
        );

        if (tr.reset_aborted || tr.rsp_err !== 1'b1) begin

            `uvm_error("UART_ERROR_TEST",
                "Expected empty RXDATA read to return error")

        end

    endtask

    // --------------------------------------------------------
    // Write ERROR_CLEAR register
    // --------------------------------------------------------

    task clear_errors(
        logic [31:0] data,
        bit [3:0] wstrb = 4'b0001,
        bit expected_err = 1'b0
    );

        mem_bus_item tr;

        bus_access(
            env.scoreboard.uart_base_addr + 32'hC,
            1'b1,
            data,
            wstrb,
            tr
        );

        if (tr.reset_aborted ||
            tr.rsp_err !== expected_err) begin

            `uvm_error("UART_ERROR_TEST",
                "Unexpected ERROR_CLEAR response")

        end

    endtask

    // --------------------------------------------------------
    // Test scenario
    // --------------------------------------------------------

    virtual task run_scenario();

        int unsigned depth;

        depth = env.scoreboard.fifo_depth;

        // ----------------------------------------------------
        // 1. False start rejection
        // ----------------------------------------------------

        send_malformed_frame(UART_FRAME_FALSE_START);

        check_rx_status(32'h0000_0000);
        check_rx_empty();

        // ----------------------------------------------------
        // 2. Framing error
        // ----------------------------------------------------

        send_malformed_frame(UART_FRAME_BAD_STOP);

        check_rx_status(32'h0000_0008);
        check_rx_empty();

        // Error must persist after register reads
        check_rx_status(32'h0000_0008);

        // ----------------------------------------------------
        // 3. Recovery after framing error
        // ----------------------------------------------------

        send_valid_frame(8'hC3);

        check_rx_status(32'h0000_000A);

        read_rx_byte(8'hC3);

        // Framing error must remain sticky
        check_rx_status(32'h0000_0008);

        // ----------------------------------------------------
        // 4. Fill RX FIFO
        // ----------------------------------------------------

        for (int i = 0; i < depth; i++) begin

            send_valid_frame(get_payload(i));

        end

        check_rx_status(32'h0000_002A);

        // ----------------------------------------------------
        // 5. Generate RX overruns
        // ----------------------------------------------------

        send_valid_frame(8'hD3);

        check_rx_status(32'h0000_002E);

        send_valid_frame(8'hE7);

        check_rx_status(32'h0000_002E);

        // ----------------------------------------------------
        // 6. Verify write-zero behavior
        // ----------------------------------------------------

        clear_errors(32'h0000_0000);

        check_rx_status(32'h0000_002E);

        // ----------------------------------------------------
        // 7. Invalid ERROR_CLEAR write strobe
        // ----------------------------------------------------

        clear_errors(
            32'h0000_000C,
            4'b0010,
            1'b1
        );

        // Neither flag should have been cleared
        check_rx_status(32'h0000_002E);

        // ----------------------------------------------------
        // 8. Selectively clear framing error
        // ----------------------------------------------------

        clear_errors(32'h0000_0008);

        // Overrun remains set
        check_rx_status(32'h0000_0026);

        // ----------------------------------------------------
        // 9. Reassert framing error
        // ----------------------------------------------------

        send_malformed_frame(UART_FRAME_BAD_STOP);

        check_rx_status(32'h0000_002E);

        // ----------------------------------------------------
        // 10. Selectively clear overrun
        // ----------------------------------------------------

        clear_errors(32'h0000_0004);

        // Framing error remains set
        check_rx_status(32'h0000_002A);

        // Clear remaining framing error
        clear_errors(32'h0000_0008);

        check_rx_status(32'h0000_0022);

        // ----------------------------------------------------
        // 11. Verify original FIFO contents were preserved
        // ----------------------------------------------------

        for (int i = 0; i < depth; i++) begin

            read_rx_byte(get_payload(i));

        end

        check_rx_status(32'h0000_0000);

        // Overflow bytes must not appear in FIFO
        check_rx_empty();

        // ----------------------------------------------------
        // 12. Verify recovery after RX overrun
        // ----------------------------------------------------

        send_valid_frame(8'hB7);

        check_rx_status(32'h0000_0002);

        read_rx_byte(8'hB7);

        check_rx_status(32'h0000_0000);

        `uvm_info("UART_ERROR_TEST",
            "UART error test scenario complete",
            UVM_LOW)

    endtask

endclass

