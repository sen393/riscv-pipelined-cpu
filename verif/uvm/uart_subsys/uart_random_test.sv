class uart_random_test extends uart_subsys_base_test;

    `uvm_component_utils(uart_random_test)

    // --------------------------------------------------------
    // Configuration
    // --------------------------------------------------------

    localparam int unsigned NUM_TX_FRAMES = 32;
    localparam int unsigned NUM_RX_ITEMS  = 32;
    localparam int unsigned BRAM_WORDS    = 8;

    // --------------------------------------------------------
    // Constructor
    // --------------------------------------------------------

    function new(
        string name = "uart_random_test",
        uvm_component parent = null
    );
        super.new(name, parent);
    endfunction

    // --------------------------------------------------------
    // Check successful bus transaction
    // --------------------------------------------------------

    function void check_success(mem_bus_item tr);

        if (tr.reset_aborted || tr.rsp_err !== 1'b0) begin

            `uvm_fatal("UART_RANDOM_TEST",
                $sformatf(
                    "Bus transaction failed at 0x%08h",
                    tr.addr
                ))

        end

    endfunction

    // --------------------------------------------------------
    // Initialize BRAM test region
    // --------------------------------------------------------

    task initialize_bram();

        mem_bus_item tr;

        for (int i = 0; i < BRAM_WORDS; i++) begin

            bus_access(
                env.scoreboard.bram_base_addr + 4*i,
                1'b1,
                32'h1234_0000 | i,
                4'b1111,
                tr
            );

            check_success(tr);

        end

    endtask

    // --------------------------------------------------------
    // Random TXDATA write
    // --------------------------------------------------------

    task random_tx_write();

        mem_bus_access_seq seq;
        logic [31:0] uart_base;

        uart_base = env.scoreboard.uart_base_addr;

        seq = mem_bus_access_seq::type_id::create("tx_seq");

        seq.tr.c_defaults.constraint_mode(0);

        if (!seq.tr.randomize() with {

            addr == local::uart_base;

            write == 1'b1;

            wstrb[0] == 1'b1;

            rsp_stall_cycles inside {[0:8]};

        }) begin

            `uvm_fatal("UART_RANDOM_TEST",
                "TX transaction randomization failed")

        end

        seq.start(env.bus_agent.seqr);

        check_success(seq.tr);

    endtask

    // --------------------------------------------------------
    // Random BRAM access
    // --------------------------------------------------------

    task random_bram_access();

        mem_bus_access_seq seq;

        logic [31:0] bram_base;
        logic [31:0] bram_last;

        bram_base = env.scoreboard.bram_base_addr;
        bram_last = bram_base + 4 * (BRAM_WORDS - 1);

        seq = mem_bus_access_seq::type_id::create("bram_seq");

        seq.tr.c_defaults.constraint_mode(0);

        if (!seq.tr.randomize() with {

            addr inside {
                [local::bram_base:local::bram_last]
            };

            addr[1:0] == 2'b00;

            if (write) {

                wstrb != 4'b0000;

            } else {

                wdata == '0;
                wstrb == '0;

            }

            rsp_stall_cycles inside {[0:8]};

        }) begin

            `uvm_fatal("UART_RANDOM_TEST",
                "BRAM transaction randomization failed")

        end

        seq.start(env.bus_agent.seqr);

        check_success(seq.tr);

    endtask

    // --------------------------------------------------------
    // Random UART RX traffic
    // --------------------------------------------------------

    task random_rx_traffic();

        uart_frame_seq seq;

        bit expected_frame_error;

        logic [31:0] expected_status;

        expected_frame_error = 1'b0;

        for (int i = 0; i < NUM_RX_ITEMS; i++) begin

            seq = uart_frame_seq::type_id::create("rx_seq");

            seq.tr.c_defaults.constraint_mode(0);

            if (!seq.tr.randomize() with {

                frame_kind dist {

                    UART_FRAME_VALID       := 80,
                    UART_FRAME_BAD_STOP    := 10,
                    UART_FRAME_FALSE_START := 10

                };

                start_delay_ps inside {[0:12499]};

                idle_bits inside {[0:2]};

            }) begin

                `uvm_fatal("UART_RANDOM_TEST",
                    "RX frame randomization failed")

            end

            seq.start(env.serial_agent.seqr);

            if (seq.tr.reset_aborted) begin

                `uvm_fatal("UART_RANDOM_TEST",
                    "Random RX frame unexpectedly aborted")

            end

            // Track expected sticky framing error
            if (seq.tr.frame_kind == UART_FRAME_BAD_STOP)
                expected_frame_error = 1'b1;

            expected_status = expected_frame_error ?
                              32'h0000_0008 : '0;

            // --------------------------------------------
            // Valid RX frame
            // --------------------------------------------

            if (seq.tr.frame_kind == UART_FRAME_VALID) begin

                check_rx_status(
                    expected_status | 32'h0000_0002
                );

                read_rx_byte(seq.tr.data);

            end

            // --------------------------------------------
            // Malformed RX frame
            // --------------------------------------------

            else begin

                check_rx_status(expected_status);

                check_rx_empty();

            end

        end

    endtask

    // --------------------------------------------------------
    // Test scenario
    // --------------------------------------------------------

    virtual task run_scenario();

        mem_bus_item tr;

        logic [31:0] status;

        if (env.scoreboard.bram_depth_words < BRAM_WORDS) begin

            `uvm_fatal("UART_RANDOM_TEST",
                "Insufficient BRAM capacity")

        end

        // ----------------------------------------------------
        // 1. Initialize memory
        // ----------------------------------------------------

        initialize_bram();

        // ----------------------------------------------------
        // 2. Concurrent randomized traffic
        // ----------------------------------------------------

        fork

            begin

                for (int i = 0; i < NUM_TX_FRAMES; i++) begin

                    random_tx_write();
                    random_bram_access();

                end

            end

            begin

                random_rx_traffic();

            end

        join

        // ----------------------------------------------------
        // 3. Clear expected sticky errors
        // ----------------------------------------------------

        bus_access(
            env.scoreboard.uart_base_addr + 32'hC,
            1'b1,
            32'h0000_000C,
            4'b0001,
            tr
        );

        check_success(tr);

        // ----------------------------------------------------
        // 4. Wait for completion
        // ----------------------------------------------------

        wait_tx_idle();

        #(1s / real'(env.serial_agent.baud_rate));

        read_status(status);

        if (status !== 32'h0000_0011) begin

            `uvm_error("UART_RANDOM_TEST",
                $sformatf(
                    "Unexpected final STATUS: 0x%08h",
                    status
                ))

        end

        `uvm_info("UART_RANDOM_TEST",
            "Constrained-random scenario complete",
            UVM_LOW)

    endtask

endclass

