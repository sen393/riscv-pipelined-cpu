class uart_subsys_base_test extends uvm_test;

    `uvm_component_utils(uart_subsys_base_test)

    uart_subsys_env env;
    virtual reset_if reset_vif;

    // --------------------------------------------------------
    // Constructor
    // --------------------------------------------------------

    function new(
        string name = "uart_subsys_base_test",
        uvm_component parent = null
    );
        super.new(name, parent);
    endfunction

    // --------------------------------------------------------
    // Build phase
    // --------------------------------------------------------

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);

        env = uart_subsys_env::type_id::create("env", this);

        if (!uvm_config_db#(virtual reset_if)::get(
            this, "", "reset_vif", reset_vif
        )) begin
            `uvm_fatal("UART_TEST", "Reset interface not found")
        end

    endfunction

    // --------------------------------------------------------
    // Run phase
    // --------------------------------------------------------

    task run_phase(uvm_phase phase);

        phase.raise_objection(this);

        // Wait for initial reset completion
        wait (env.bus_agent.vif.rst === 1'b0);

        // Allow verification components to become ready
        repeat (2) @(negedge env.bus_agent.vif.clk);

        run_scenario();

        phase.drop_objection(this);

    endtask

    // --------------------------------------------------------
    // Test-specific behavior
    // --------------------------------------------------------

    virtual task run_scenario();

        `uvm_fatal("UART_TEST",
            "Base test cannot be run directly")

    endtask

    // --------------------------------------------------------
    // Execute memory bus transaction
    // --------------------------------------------------------

    task bus_access(
        input  bit [31:0] addr,
        input  bit        write,
        input  bit [31:0] wdata,
        input  bit [3:0]  wstrb,
        output mem_bus_item tr,
        input  int unsigned rsp_stall_cycles = 0
    );

        mem_bus_access_seq seq;

        seq = mem_bus_access_seq::type_id::create("seq");

        seq.tr.addr             = addr;
        seq.tr.write            = write;
        seq.tr.wdata            = wdata;
        seq.tr.wstrb            = wstrb;
        seq.tr.rsp_stall_cycles = rsp_stall_cycles;

        seq.start(env.bus_agent.seqr);

        tr = seq.tr;

    endtask

    // --------------------------------------------------------
    // Send UART frame
    // --------------------------------------------------------

    task send_uart_frame(
        input  logic [7:0] data,
        output uart_item   tr,
        input  uart_frame_kind_e frame_kind = UART_FRAME_VALID,
        input  int unsigned start_delay_ps = 0,
        input  int unsigned idle_bits      = 0
    );

        uart_frame_seq seq;

        seq = uart_frame_seq::type_id::create("seq");

        seq.tr.data           = data;
        seq.tr.frame_kind     = frame_kind;
        seq.tr.start_delay_ps = start_delay_ps;
        seq.tr.idle_bits      = idle_bits;

        seq.start(env.serial_agent.seqr);

        tr = seq.tr;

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

            `uvm_fatal("UART_TEST",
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

            `uvm_fatal("UART_TEST",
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

            `uvm_fatal("UART_TEST",
                "RXDATA read failed")

        end

        if (tr.rdata !== {24'b0, expected_data}) begin

            `uvm_error("UART_TEST",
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

            `uvm_error("UART_TEST",
                $sformatf(
                    "RX STATUS mismatch: expected=0x%08h actual=0x%08h",
                    expected,
                    status & 32'h0000_002E
                ))

        end

    endtask

    // --------------------------------------------------------
    // Wait for transmitter to become idle
    // --------------------------------------------------------

    task wait_tx_idle();

        logic [31:0] status;
        realtime bit_period;

        bit_period = 1s / real'(env.serial_agent.baud_rate);

        do begin

            read_status(status);

            if ((status & 32'h0000_0051) !==
                           32'h0000_0011) begin

                #(bit_period);

            end

        end while ((status & 32'h0000_0051) !==
                             32'h0000_0011);

    endtask

    // --------------------------------------------------------
    // Apply system reset
    // --------------------------------------------------------

    task apply_reset(int unsigned cycles = 5);

        reset_vif.pulse_reset(cycles);

        // Allow agents and reference model to resynchronize
        repeat (2) @(negedge reset_vif.clk);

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

            `uvm_error("UART_TEST",
                "Expected empty RXDATA read to return error")

        end

    endtask

endclass

