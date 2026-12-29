`uvm_analysis_imp_decl(_bus_req)
`uvm_analysis_imp_decl(_uart_rx)
`uvm_analysis_imp_decl(_uart_tx)
`uvm_analysis_imp_decl(_bus_completed)

class uart_subsys_scoreboard extends uvm_scoreboard;

    `uvm_component_utils(uart_subsys_scoreboard)

    // --------------------------------------------------------
    // Analysis implementations
    // --------------------------------------------------------

    uvm_analysis_imp_bus_req #(
        mem_bus_item,
        uart_subsys_scoreboard
    ) bus_req_imp;

    uvm_analysis_imp_uart_rx #(
        uart_item,
        uart_subsys_scoreboard
    ) uart_rx_imp;

    uvm_analysis_imp_uart_tx #(
        uart_item,
        uart_subsys_scoreboard
    ) uart_tx_imp;

    uvm_analysis_imp_bus_completed #(
        mem_bus_item,
        uart_subsys_scoreboard
    ) bus_completed_imp;

    // --------------------------------------------------------
    // Configuration
    // --------------------------------------------------------

    logic [31:0] uart_base_addr;
    int unsigned fifo_depth;

    logic [31:0] bram_base_addr;
    int unsigned bram_depth_words;

    virtual mem_bus_if vif;

    // --------------------------------------------------------
    // Reference queues
    // --------------------------------------------------------

    logic [7:0] expected_tx_q[$];
    logic [7:0] expected_rx_q[$];

    // --------------------------------------------------------
    // BRAM reference model
    // --------------------------------------------------------

    logic [31:0] bram_model [bit [31:0]];

    // --------------------------------------------------------
    // Exchange fields
    // --------------------------------------------------------

    bit         rx_exchange_armed;
    bit         rx_exchange_deferred;
    logic [7:0] rx_exchange_data;

    // --------------------------------------------------------
    // Expected bus response
    // --------------------------------------------------------

    typedef struct packed {
        logic [31:0] rdata;
        bit          err;
        bit   [31:0] data_mask;
    } expected_rsp_t;

    expected_rsp_t pending_rsp;
    bit            pending_rsp_valid;

    // --------------------------------------------------------
    // Constructor
    // --------------------------------------------------------

    function new(
        string name = "uart_subsys_scoreboard",
        uvm_component parent = null
    );
        super.new(name, parent);

        bus_req_imp = new("bus_req_imp", this);
        uart_rx_imp = new("uart_rx_imp", this);
        uart_tx_imp = new("uart_tx_imp", this);
        bus_completed_imp = new("bus_completed_imp", this);
    endfunction

    // --------------------------------------------------------
    // Build phase
    // --------------------------------------------------------

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);

        if (!uvm_config_db#(logic [31:0])::get(
            this, "", "uart_base_addr", uart_base_addr
        )) begin
            uart_base_addr = 32'h1000_0000;
        end

        if (!uvm_config_db#(int unsigned)::get(
            this, "", "fifo_depth", fifo_depth
        )) begin
            fifo_depth = 8;
        end

        if (fifo_depth == 0) begin
            `uvm_fatal("UART_SB", "FIFO depth cannot be zero")
        end

        if (!uvm_config_db#(logic [31:0])::get(
            this, "", "bram_base_addr", bram_base_addr
        )) begin
            bram_base_addr = 32'h0000_0000;
        end

        if (!uvm_config_db#(int unsigned)::get(
            this, "", "bram_depth_words", bram_depth_words
        )) begin
            bram_depth_words = 1024;
        end

        if (!uvm_config_db#(virtual mem_bus_if)::get(
            this, "", "vif", vif
        )) begin
            `uvm_fatal("UART_SB", "Virtual interface not found")
        end

    endfunction

    // --------------------------------------------------------
    // Run phase
    // --------------------------------------------------------

    task run_phase(uvm_phase phase);

        bit in_reset;

        in_reset = 1'b0;

        forever begin

            @(posedge vif.clk);

            if (vif.rst !== 1'b0) begin

                if (!in_reset)
                    reset_model();

                in_reset = 1'b1;

            end else begin

                in_reset = 1'b0;

            end

        end

    endtask

    // --------------------------------------------------------
    // Check phase
    // --------------------------------------------------------

    function void check_phase(uvm_phase phase);
        super.check_phase(phase);

        if (expected_tx_q.size() != 0) begin

            `uvm_error("UART_SB",
                $sformatf(
                    "%0d expected TX bytes were not transmitted",
                    expected_tx_q.size()
                ))

        end

        if (expected_rx_q.size() != 0) begin

            `uvm_error("UART_SB",
                $sformatf(
                    "%0d expected RX bytes were not read",
                    expected_rx_q.size()
                ))

        end

        if (pending_rsp_valid) begin

            `uvm_error("UART_SB",
                "Bus response still pending at end of test")

        end

        if (rx_exchange_armed || rx_exchange_deferred) begin

            `uvm_error("UART_SB",
                "Incomplete expected RX FIFO exchange")

        end

    endfunction

    // --------------------------------------------------------
    // Accepted bus requests
    // --------------------------------------------------------

    function void write_bus_req(mem_bus_item tr);

        if (pending_rsp_valid) begin

            `uvm_error("UART_SB",
                "New request observed while response is pending")

            return;

        end

        pending_rsp       = predict_request(tr);
        pending_rsp_valid = 1'b1;

    endfunction

    // --------------------------------------------------------
    // Predict response to accepted bus request
    // --------------------------------------------------------

    function expected_rsp_t predict_request(mem_bus_item tr);

        expected_rsp_t rsp;

        // Default: successful response with zero data
        rsp           = '0;
        rsp.data_mask = '1;

        // ----------------------------------------------------
        // BRAM address range
        // ----------------------------------------------------

        if ((tr.addr >= bram_base_addr) &&
            (((tr.addr - bram_base_addr) >> 2) < bram_depth_words)) begin

            return predict_bram(tr);

        end

        // ----------------------------------------------------
        // UART address range
        // ----------------------------------------------------

        if ((tr.addr >= uart_base_addr) &&
            ((tr.addr - uart_base_addr) < 32'd16)) begin

            case (tr.addr - uart_base_addr)

                // TXDATA
                32'h0: begin

                    if (tr.write && tr.wstrb[0]) begin

                        expected_tx_q.push_back(tr.wdata[7:0]);

                        `uvm_info("UART_SB",
                            $sformatf("Expected TX byte: 0x%02h",
                                      tr.wdata[7:0]),
                            UVM_MEDIUM)

                    end else begin

                        rsp.err = 1'b1;

                    end

                end

                // STATUS
                32'h4: begin

                    if (tr.write) begin

                        rsp.err = 1'b1;

                    end else begin

                        // Check reserved bits only
                        rsp.data_mask = 32'hFFFF_FF80;

                    end

                end

                // RXDATA
                32'h8: begin

                    if (tr.write || expected_rx_q.size() == 0) begin

                        rsp.err = 1'b1;

                    end else begin

                        rsp.rdata[7:0] = expected_rx_q.pop_front();

                        if (rx_exchange_deferred) begin

                            expected_rx_q.push_back(rx_exchange_data);

                            rx_exchange_deferred = 1'b0;

                        end

                    end

                end

                // ERROR_CLEAR
                32'hC: begin

                    if (!tr.write || !tr.wstrb[0])
                        rsp.err = 1'b1;

                end

                // Invalid UART register address
                default: begin
                    rsp.err = 1'b1;
                end

            endcase

            return rsp;

        end

        // ----------------------------------------------------
        // Unmapped address
        // ----------------------------------------------------

        rsp.err = 1'b1;

        return rsp;

    endfunction

    // --------------------------------------------------------
    // Predict BRAM transaction
    // --------------------------------------------------------

    function expected_rsp_t predict_bram(mem_bus_item tr);

        expected_rsp_t rsp;

        bit   [31:0] word_index;
        logic [31:0] word_data;

        rsp           = '0;
        rsp.data_mask = '1;

        // Convert byte address to word index
        word_index = (tr.addr - bram_base_addr) >> 2;

        // Retrieve existing reference word
        if (bram_model.exists(word_index))
            word_data = bram_model[word_index];
        else
            word_data = 'x;

        // ----------------------------------------------------
        // Write transaction
        // ----------------------------------------------------

        if (tr.write) begin

            for (int i = 0; i < 4; i++) begin

                if (tr.wstrb[i])
                    word_data[8*i +: 8] = tr.wdata[8*i +: 8];

            end

            bram_model[word_index] = word_data;

        end

        // ----------------------------------------------------
        // Read transaction
        // ----------------------------------------------------

        else begin

            rsp.rdata = word_data;

            // Only compare initialized bytes
            for (int i = 0; i < 4; i++) begin

                if ($isunknown(word_data[8*i +: 8]))
                    rsp.data_mask[8*i +: 8] = '0;

            end

        end

        return rsp;

    endfunction

    // --------------------------------------------------------
    // Completed bus transactions
    // --------------------------------------------------------

    function void write_bus_completed(mem_bus_item tr);

        // Reset may abort an outstanding response
        if (tr.reset_aborted) begin

            pending_rsp_valid = 1'b0;
            return;

        end

        // A response must have a corresponding expectation
        if (!pending_rsp_valid) begin

            `uvm_error("UART_SB",
                "Completed transaction without expected response")

            return;

        end

        // ----------------------------------------------------
        // Compare response error
        // ----------------------------------------------------

        if (tr.rsp_err !== pending_rsp.err) begin

            `uvm_error("UART_SB",
                $sformatf(
                    "Bus error mismatch at 0x%08h: expected=%b actual=%b",
                    tr.addr,
                    pending_rsp.err,
                    tr.rsp_err
                ))

        end

        // ----------------------------------------------------
        // Compare response data
        // ----------------------------------------------------

        if ((tr.rdata & pending_rsp.data_mask) !==
            (pending_rsp.rdata & pending_rsp.data_mask)) begin

            `uvm_error("UART_SB",
                $sformatf(
                    "Bus data mismatch at 0x%08h: expected=0x%08h actual=0x%08h mask=0x%08h",
                    tr.addr,
                    pending_rsp.rdata,
                    tr.rdata,
                    pending_rsp.data_mask
                ))

        end else if (tr.rsp_err === pending_rsp.err) begin

            `uvm_info("UART_SB",
                $sformatf("Bus response matched at 0x%08h", tr.addr),
                UVM_MEDIUM)

        end

        pending_rsp_valid = 1'b0;

    endfunction

    // --------------------------------------------------------
    // Observed UART RX traffic
    // --------------------------------------------------------

    function void write_uart_rx(uart_item tr);

        if (tr.reset_aborted)
            return;

        case (tr.frame_kind)

            UART_FRAME_VALID: begin
                if (rx_exchange_armed) begin

                    rx_exchange_armed = 1'b0;

                    if (expected_rx_q.size() == fifo_depth) begin

                        rx_exchange_data     = tr.data;
                        rx_exchange_deferred = 1'b1;

                        return;

                    end

                end

                if (expected_rx_q.size() < fifo_depth) begin

                    expected_rx_q.push_back(tr.data);

                    `uvm_info("UART_SB",
                        $sformatf("Expected RX byte: 0x%02h",
                                  tr.data),
                        UVM_MEDIUM)

                end else begin

                    `uvm_info("UART_SB",
                        $sformatf("Expected RX overrun: 0x%02h",
                                  tr.data),
                        UVM_MEDIUM)

                end

            end

            UART_FRAME_BAD_STOP: begin

                `uvm_info("UART_SB",
                    "Discarding frame with invalid stop bit",
                    UVM_MEDIUM)

            end

            UART_FRAME_FALSE_START: begin

                `uvm_info("UART_SB",
                    "Ignoring false start",
                    UVM_MEDIUM)

            end

        endcase

    endfunction

    // --------------------------------------------------------
    // Observed UART TX traffic
    // --------------------------------------------------------

    function void write_uart_tx(uart_item tr);

        logic [7:0] expected_data;

        if (tr.reset_aborted)
            return;

        // DUT must transmit valid frames
        if (tr.frame_kind != UART_FRAME_VALID) begin

            `uvm_error("UART_SB", "DUT transmitted invalid frame")
            return;

        end

        // Detect unexpected transmissions
        if (expected_tx_q.size() == 0) begin

            `uvm_error("UART_SB",
                $sformatf("Unexpected TX byte: 0x%02h", tr.data))
            return;

        end

        expected_data = expected_tx_q.pop_front();

        // Compare transmitted byte
        if (tr.data !== expected_data) begin

            `uvm_error("UART_SB",
                $sformatf("TX mismatch: expected=0x%02h actual=0x%02h",
                          expected_data, tr.data))

        end else begin

            `uvm_info("UART_SB",
                $sformatf("TX matched: 0x%02h", tr.data),
                UVM_MEDIUM)

        end

    endfunction

    // --------------------------------------------------------
    // Reset reference model
    // --------------------------------------------------------

    function void reset_model();

        expected_tx_q.delete();
        expected_rx_q.delete();

        pending_rsp       = '0;
        pending_rsp_valid = 1'b0;

        rx_exchange_armed    = 1'b0;
        rx_exchange_deferred = 1'b0;

        `uvm_info("UART_SB",
            "UART reference model reset",
            UVM_MEDIUM)

    endfunction

    // --------------------------------------------------------
    // Exchange function
    // --------------------------------------------------------

    function void arm_rx_exchange();

        if (expected_rx_q.size() != fifo_depth ||
            rx_exchange_armed ||
            rx_exchange_deferred) begin

            `uvm_fatal("UART_SB",
                "Invalid state for expected full RX exchange")

        end

        rx_exchange_armed = 1'b1;

    endfunction

endclass

