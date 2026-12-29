`uvm_analysis_imp_decl(_cov_bus)
`uvm_analysis_imp_decl(_cov_rx)
`uvm_analysis_imp_decl(_cov_tx)


class uart_subsys_coverage extends uvm_component;

    `uvm_component_utils(uart_subsys_coverage)

    // --------------------------------------------------------
    // Analysis implementations
    // --------------------------------------------------------

    uvm_analysis_imp_cov_bus #(
        mem_bus_item,
        uart_subsys_coverage
    ) bus_imp;

    uvm_analysis_imp_cov_rx #(
        uart_item,
        uart_subsys_coverage
    ) rx_imp;

    uvm_analysis_imp_cov_tx #(
        uart_item,
        uart_subsys_coverage
    ) tx_imp;

    // --------------------------------------------------------
    // Configuration
    // --------------------------------------------------------

    logic [31:0] uart_base_addr;
    logic [31:0] bram_base_addr;
    int unsigned bram_depth_words;

    // --------------------------------------------------------
    // Address classification
    // --------------------------------------------------------

    typedef enum {
        REGION_BRAM,
        REGION_TXDATA,
        REGION_STATUS,
        REGION_RXDATA,
        REGION_ERROR_CLEAR,
        REGION_UART_RESERVED,
        REGION_UNMAPPED
    } bus_region_e;

    // --------------------------------------------------------
    // Memory bus coverage
    // --------------------------------------------------------

    covergroup bus_cg with function sample(
        bus_region_e region,
        bit write,
        logic rsp_err,
        bit [3:0] wstrb,
        int unsigned stalls,
        bit aborted
    );

        option.per_instance = 1;

        cp_region: coverpoint region;

        cp_operation: coverpoint write {
            bins read_access  = {0};
            bins write_access = {1};
        }

        cp_response: coverpoint rsp_err iff (!aborted) {
            bins success = {0};
            bins failure = {1};
        }

        cp_strobe: coverpoint wstrb iff (write) {
            bins masks[] = {[0:15]};
        }

        cp_backpressure: coverpoint stalls iff (!aborted) {
            bins none     = {0};
            bins short    = {[1:3]};
            bins extended = {[4:$]};
        }

        cp_aborted: coverpoint aborted {
            bins completed = {0};
            bins reset_interrupted = {1};
        }

        cx_region_operation: cross cp_region, cp_operation;

    endgroup

    // --------------------------------------------------------
    // UART RX coverage
    // --------------------------------------------------------

    covergroup rx_cg with function sample(
        uart_frame_kind_e frame_kind,
        logic [7:0] data
    );

        option.per_instance = 1;

        cp_frame_kind: coverpoint frame_kind;

        cp_data: coverpoint data
            iff (frame_kind == UART_FRAME_VALID) {

            bins all_zero = {8'h00};
            bins all_one  = {8'hFF};

            bins alternating[] = {8'h55, 8'hAA};

            bins other = {
                [8'h01:8'h54],
                [8'h56:8'hA9],
                [8'hAB:8'hFE]
            };

        }

    endgroup

    // --------------------------------------------------------
    // UART TX coverage
    // --------------------------------------------------------

    covergroup tx_cg with function sample(
        logic [7:0] data
    );

        option.per_instance = 1;

        cp_data: coverpoint data {

            bins all_zero = {8'h00};
            bins all_one  = {8'hFF};

            bins alternating[] = {8'h55, 8'hAA};

            bins other = {
                [8'h01:8'h54],
                [8'h56:8'hA9],
                [8'hAB:8'hFE]
            };

        }

    endgroup

    // --------------------------------------------------------
    // STATUS register coverage
    // --------------------------------------------------------

    covergroup status_cg with function sample(
        logic [6:0] status
    );

        option.per_instance = 1;

        cp_tx_ready: coverpoint status[0];
        cp_tx_empty: coverpoint status[4];
        cp_tx_busy:  coverpoint status[6];

        cp_rx_state: coverpoint {status[5], status[1]} {

            bins empty     = {2'b00};
            bins nonempty  = {2'b01};
            bins full      = {2'b11};

        }

        cp_errors: coverpoint status[3:2] {

            bins no_error     = {2'b00};
            bins overrun_only = {2'b01};
            bins framing_only = {2'b10};
            bins both_errors  = {2'b11};

        }

    endgroup

    // --------------------------------------------------------
    // Constructor
    // --------------------------------------------------------

    function new(
        string name = "uart_subsys_coverage",
        uvm_component parent = null
    );
        super.new(name, parent);

        bus_imp = new("bus_imp", this);
        rx_imp  = new("rx_imp", this);
        tx_imp  = new("tx_imp", this);

        bus_cg    = new();
        rx_cg     = new();
        tx_cg     = new();
        status_cg = new();

    endfunction

    // --------------------------------------------------------
    // Build phase
    // --------------------------------------------------------

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);

        if (!uvm_config_db#(logic [31:0])::get(
            this, "", "uart_base_addr", uart_base_addr
        ))
            uart_base_addr = 32'h1000_0000;

        if (!uvm_config_db#(logic [31:0])::get(
            this, "", "bram_base_addr", bram_base_addr
        ))
            bram_base_addr = 32'h0000_0000;

        if (!uvm_config_db#(int unsigned)::get(
            this, "", "bram_depth_words", bram_depth_words
        ))
            bram_depth_words = 1024;

    endfunction

    // --------------------------------------------------------
    // Classify bus address
    // --------------------------------------------------------

    function bus_region_e classify_address(
        logic [31:0] addr
    );

        if ((addr >= bram_base_addr) &&
            (((addr - bram_base_addr) >> 2) <
                bram_depth_words)) begin

            return REGION_BRAM;

        end

        if ((addr >= uart_base_addr) &&
            ((addr - uart_base_addr) < 32'd16)) begin

            case (addr - uart_base_addr)

                32'h0: return REGION_TXDATA;
                32'h4: return REGION_STATUS;
                32'h8: return REGION_RXDATA;
                32'hC: return REGION_ERROR_CLEAR;

                default:
                    return REGION_UART_RESERVED;

            endcase

        end

        return REGION_UNMAPPED;

    endfunction

    // --------------------------------------------------------
    // Observe completed bus transactions
    // --------------------------------------------------------

    function void write_cov_bus(mem_bus_item tr);

        bus_region_e region;

        region = classify_address(tr.addr);

        bus_cg.sample(
            region,
            tr.write,
            tr.rsp_err,
            tr.wstrb,
            tr.rsp_stall_cycles,
            tr.reset_aborted
        );

        if (!tr.reset_aborted &&
            !tr.write &&
            tr.rsp_err === 1'b0 &&
            region == REGION_STATUS) begin

            status_cg.sample(tr.rdata[6:0]);

        end

    endfunction

    // --------------------------------------------------------
    // Observe serial RX frames
    // --------------------------------------------------------

    function void write_cov_rx(uart_item tr);

        if (!tr.reset_aborted)
            rx_cg.sample(tr.frame_kind, tr.data);

    endfunction

    // --------------------------------------------------------
    // Observe serial TX frames
    // --------------------------------------------------------

    function void write_cov_tx(uart_item tr);

        if (!tr.reset_aborted &&
            tr.frame_kind == UART_FRAME_VALID)
            tx_cg.sample(tr.data);

    endfunction

    // --------------------------------------------------------
    // Report functional coverage
    // --------------------------------------------------------

    function void report_phase(uvm_phase phase);
        super.report_phase(phase);

        `uvm_info("UART_COV",
            $sformatf(
                "Bus: %.2f%% | RX: %.2f%% | TX: %.2f%% | STATUS: %.2f%%",
                bus_cg.get_inst_coverage(),
                rx_cg.get_inst_coverage(),
                tx_cg.get_inst_coverage(),
                status_cg.get_inst_coverage()
            ),
            UVM_LOW)

    endfunction

endclass

