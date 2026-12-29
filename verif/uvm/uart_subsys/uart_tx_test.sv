class uart_tx_test extends uart_subsys_base_test;

    `uvm_component_utils(uart_tx_test)

    // --------------------------------------------------------
    // Constructor
    // --------------------------------------------------------

    function new(
        string name = "uart_tx_test",
        uvm_component parent = null
    );
        super.new(name, parent);
    endfunction

    // --------------------------------------------------------
    // Write byte to TXDATA
    // --------------------------------------------------------

    task write_tx_byte(logic [7:0] data);

        mem_bus_item tr;

        bus_access(
            env.scoreboard.uart_base_addr,
            1'b1,
            {24'b0, data},
            4'b0001,
            tr
        );

        if (tr.reset_aborted || tr.rsp_err !== 1'b0) begin

            `uvm_fatal("UART_TX_TEST",
                "TXDATA write failed")

        end

    endtask

    // --------------------------------------------------------
    // Read STATUS
    // --------------------------------------------------------

    task read_status(output logic [31:0] status);

        mem_bus_item tr;

        bus_access(
            env.scoreboard.uart_base_addr + 32'h4,
            1'b0,
            '0,
            '0,
            tr
        );

        if (tr.reset_aborted || tr.rsp_err !== 1'b0) begin

            `uvm_fatal("UART_TX_TEST",
                "STATUS read failed")

        end

        status = tr.rdata;

    endtask

    // --------------------------------------------------------
    // Test payload patterns
    // --------------------------------------------------------

    function logic [7:0] get_payload(int unsigned index);

        case (index % 8)

            0: return 8'h00;
            1: return 8'hFF;
            2: return 8'h55;
            3: return 8'hAA;
            4: return 8'hAB;
            5: return 8'h01;
            6: return 8'h80;
            7: return 8'h7E;

        endcase

    endfunction

    // --------------------------------------------------------
    // Test scenario
    // --------------------------------------------------------

    virtual task run_scenario();

        logic [31:0] status;

        int unsigned depth;

        realtime bit_period;
        realtime start_time;

        depth = env.scoreboard.fifo_depth;

        bit_period = 1s / real'(env.serial_agent.baud_rate);

        // ----------------------------------------------------
        // 1. Verify initial STATUS
        // ----------------------------------------------------

        read_status(status);

        if (status !== 32'h0000_0011) begin

            `uvm_error("UART_TX_TEST",
                $sformatf(
                    "Incorrect initial STATUS: 0x%08h",
                    status
                ))

        end

        // ----------------------------------------------------
        // 2. Fill transmitter and TX FIFO
        // ----------------------------------------------------

        for (int i = 0; i < depth + 1; i++) begin

            write_tx_byte(get_payload(i));

        end

        // ----------------------------------------------------
        // 3. Verify TX FIFO full and transmitter busy
        // ----------------------------------------------------

        read_status(status);

        if ((status & 32'h0000_0051) !==
                       32'h0000_0040) begin

            `uvm_error("UART_TX_TEST",
                $sformatf(
                    "Expected full TX FIFO: STATUS=0x%08h",
                    status
                ))

        end

        // ----------------------------------------------------
        // 4. Exercise TX request backpressure
        // ----------------------------------------------------

        start_time = $realtime;

        write_tx_byte(get_payload(depth + 1));

        if (($realtime - start_time) < 5.0 * bit_period) begin

            `uvm_error("UART_TX_TEST",
                "TXDATA write completed without expected stall")

        end

        // ----------------------------------------------------
        // 5. Wait for all transmissions to finish
        // ----------------------------------------------------

        do begin

            read_status(status);

            if ((status & 32'h0000_0051) !==
                           32'h0000_0011) begin

                #(bit_period);

            end

        end while ((status & 32'h0000_0051) !==
                             32'h0000_0011);

        // Additional idle observation interval
        #(bit_period);

        `uvm_info("UART_TX_TEST",
            "TX test scenario complete",
            UVM_LOW)

    endtask

endclass

