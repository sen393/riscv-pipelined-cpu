class uart_full_duplex_test extends uart_subsys_base_test;

    `uvm_component_utils(uart_full_duplex_test)

    // --------------------------------------------------------
    // Constructor
    // --------------------------------------------------------

    function new(
        string name = "uart_full_duplex_test",
        uvm_component parent = null
    );
        super.new(name, parent);
    endfunction

    // --------------------------------------------------------
    // Exercise BRAM during UART traffic
    // --------------------------------------------------------

    task exercise_bram(int unsigned index);

        mem_bus_item tr;

        logic [31:0] addr;
        logic [31:0] data;

        addr = env.scoreboard.bram_base_addr +
               4 * (index % env.scoreboard.bram_depth_words);

        data = 32'hCAFE_0000 | index;

        // Write
        bus_access(
            addr,
            1'b1,
            data,
            4'b1111,
            tr,
            2
        );

        if (tr.reset_aborted || tr.rsp_err !== 1'b0) begin

            `uvm_fatal("UART_DUPLEX_TEST",
                "Concurrent BRAM write failed")

        end

        // Read
        bus_access(
            addr,
            1'b0,
            '0,
            '0,
            tr,
            3
        );

        if (tr.reset_aborted ||
            tr.rsp_err !== 1'b0 ||
            tr.rdata !== data) begin

            `uvm_error("UART_DUPLEX_TEST",
                $sformatf(
                    "Concurrent BRAM read mismatch at 0x%08h",
                    addr
                ))

        end

    endtask

    // --------------------------------------------------------
    // Test scenario
    // --------------------------------------------------------

    virtual task run_scenario();

        int unsigned frame_count;

        logic [31:0] status;

        realtime bit_period;

        frame_count = 2 * env.scoreboard.fifo_depth + 3;

        bit_period = 1s / real'(env.serial_agent.baud_rate);

        // ----------------------------------------------------
        // 1. Begin transmission
        // ----------------------------------------------------

        write_tx_byte(get_payload(0));

        read_status(status);

        if (status[6] !== 1'b1) begin

            `uvm_error("UART_DUPLEX_TEST",
                "Transmitter did not become busy")

        end

        // ----------------------------------------------------
        // 2. Concurrent TX, RX, and BRAM traffic
        // ----------------------------------------------------

        fork

            // TX and BRAM traffic
            begin

                for (int i = 1; i < frame_count; i++) begin

                    write_tx_byte(get_payload(i));

                    // Interleave BRAM transactions
                    if ((i % 4) == 0)
                        exercise_bram(i);

                end

            end

            // RX traffic
            begin

                logic [7:0] rx_data;

                for (int i = 0; i < frame_count; i++) begin

                    rx_data = 8'(i * 17 + 32'h23);

                    send_valid_frame(
                        rx_data,
                        (i * 1379) % 12500
                    );

                    read_rx_byte(rx_data);

                end

            end

        join

        // ----------------------------------------------------
        // 3. Wait for all pending TX frames
        // ----------------------------------------------------

        wait_tx_idle();

        #(bit_period);

        // ----------------------------------------------------
        // 4. Check final peripheral state
        // ----------------------------------------------------

        read_status(status);

        if (status !== 32'h0000_0011) begin

            `uvm_error("UART_DUPLEX_TEST",
                $sformatf(
                    "Unexpected final STATUS: 0x%08h",
                    status
                ))

        end

        `uvm_info("UART_DUPLEX_TEST",
            $sformatf(
                "Full-duplex scenario complete: %0d TX and RX frames",
                frame_count
            ),
            UVM_LOW)

    endtask

endclass

