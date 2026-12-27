module uart_mmio #(
    parameter int unsigned CLK_HZ     = 80_000_000,
    parameter int unsigned BAUD_RATE  = 115_200,
    parameter int unsigned FIFO_DEPTH = 8,
    parameter logic [31:0] BASE_ADDR  = 32'h1000_0000
)(
    input  logic clk,
    input  logic rst,

    mem_bus_if.slave bus,

    input  logic uart_rx,
    output logic uart_tx
);

    // --------------------------------------------------------
    // Register addresses
    // --------------------------------------------------------

    localparam logic [31:0] TXDATA_ADDR      = BASE_ADDR;
    localparam logic [31:0] STATUS_ADDR      = BASE_ADDR + 32'h4;
    localparam logic [31:0] RXDATA_ADDR      = BASE_ADDR + 32'h8;
    localparam logic [31:0] ERROR_CLEAR_ADDR = BASE_ADDR + 32'hC;
    
    // --------------------------------------------------------
    // Internal signals
    // --------------------------------------------------------
    
    logic tick;

    // TX FIFO
    logic       tx_fifo_in_valid;
    logic       tx_fifo_in_ready;
    logic       tx_fifo_out_valid;
    logic       tx_fifo_full;
    logic       tx_fifo_empty;
    logic [7:0] tx_fifo_rd_data;

    // UART transmitter
    logic tx_core_ready;
    logic tx_core_busy;

    // RX FIFO
    logic       rx_fifo_in_ready;
    logic       rx_fifo_out_valid;
    logic       rx_fifo_out_ready;
    logic       rx_fifo_full;
    logic       rx_fifo_empty;
    logic [7:0] rx_fifo_rd_data;

    // UART receiver
    logic       rx_valid;
    logic [7:0] rx_data;
    logic       frame_error;

    // Sticky errors
    logic rx_overrun_q;
    logic frame_error_q;

    logic rx_overrun_event;
    logic clear_overrun;
    logic clear_frame_error;

    // Bus control
    logic        req_fire;
    logic        rsp_fire;
    logic        txdata_wr;
    logic        error_clear_wr;

    logic        rsp_valid_q;
    logic [31:0] rsp_rdata_q;
    logic        rsp_err_q;

    logic [31:0] status_word;
    
    // --------------------------------------------------------
    // Baud rate gen
    // --------------------------------------------------------

    uart_baud_gen #(
        .CLK_HZ            (CLK_HZ),
        .OVER_SAMPLING_RATE(16),
        .BAUD_RATE         (BAUD_RATE)
     ) u_baud_gen (
        .clk (clk),
        .rst (rst),
        .tick(tick)
    );

    // --------------------------------------------------------
    // TX FIFO
    // --------------------------------------------------------

    sync_fifo #(
        .DATA_W(8),
        .DEPTH (FIFO_DEPTH)
     ) u_tx_fifo (
        .clk      (clk),
        .rst      (rst),

        .in_valid (tx_fifo_in_valid),
        .in_ready (tx_fifo_in_ready),
        .wr_data  (bus.req_wdata[7:0]),

        .out_valid(tx_fifo_out_valid),
        .out_ready(tx_core_ready),
        .rd_data  (tx_fifo_rd_data),

        .full     (tx_fifo_full),
        .empty    (tx_fifo_empty)
    );

    // --------------------------------------------------------
    // TX
    // --------------------------------------------------------

    uart_tx #(
        .CLK_HZ   (CLK_HZ),
        .BAUD_RATE(BAUD_RATE)
     ) u_tx (
        .clk     (clk),
        .rst     (rst),

        .tx_valid(tx_fifo_out_valid),
        .tx_ready(tx_core_ready),
        .tx_data (tx_fifo_rd_data),
        .tx_busy (tx_core_busy),

        .tx      (uart_tx)
    );

    // --------------------------------------------------------
    // RX FIFO
    // --------------------------------------------------------

    sync_fifo #(
        .DATA_W(8),
        .DEPTH (FIFO_DEPTH)
     ) u_rx_fifo (
        .clk      (clk),
        .rst      (rst),

        .in_valid (rx_valid),
        .in_ready (rx_fifo_in_ready),
        .wr_data  (rx_data),

        .out_valid(rx_fifo_out_valid),
        .out_ready(rx_fifo_out_ready),
        .rd_data  (rx_fifo_rd_data),

        .full     (rx_fifo_full),
        .empty    (rx_fifo_empty)
    );

    // --------------------------------------------------------
    // RX
    // --------------------------------------------------------

    uart_rx u_rx (
        .clk        (clk),
        .rst        (rst),
        .rx         (uart_rx),
        .tick       (tick),
        .rx_valid   (rx_valid),
        .rx_data    (rx_data),
        .frame_error(frame_error)
    );

    // --------------------------------------------------------
    // STATUS register
    // --------------------------------------------------------

    always_comb begin
        status_word = '0;

        status_word[0] = !tx_fifo_full;
        status_word[1] = !rx_fifo_empty;
        status_word[2] = rx_overrun_q;
        status_word[3] = frame_error_q;
        status_word[4] = tx_fifo_empty;
        status_word[5] = rx_fifo_full;
        status_word[6] = tx_core_busy;
    end

    // --------------------------------------------------------
    // Request decode
    // --------------------------------------------------------

    assign txdata_wr =
        bus.req_write &&
        (bus.req_addr == TXDATA_ADDR) &&
        bus.req_wstrb[0];

    assign error_clear_wr =
        bus.req_write &&
        (bus.req_addr == ERROR_CLEAR_ADDR) &&
        bus.req_wstrb[0];

    // --------------------------------------------------------
    // Bus handshake
    // --------------------------------------------------------

    assign tx_fifo_in_valid =
        !rst &&
        !rsp_valid_q &&
        bus.req_valid &&
        txdata_wr;

    assign bus.req_ready =
        !rst &&
        !rsp_valid_q &&
        (!tx_fifo_in_valid || tx_fifo_in_ready);

    assign req_fire = bus.req_valid && bus.req_ready;
    assign rsp_fire = bus.rsp_valid && bus.rsp_ready;

    assign bus.rsp_valid = !rst && rsp_valid_q;
    assign bus.rsp_rdata = rsp_rdata_q;
    assign bus.rsp_err   = rsp_err_q;

    // Dequeue only on an accepted RXDATA read
    assign rx_fifo_out_ready =
        req_fire &&
        !bus.req_write &&
        (bus.req_addr == RXDATA_ADDR);

    // --------------------------------------------------------
    // Error detection and clearing
    // --------------------------------------------------------

    assign rx_overrun_event =
        rx_valid && !rx_fifo_in_ready;

    assign clear_overrun =
        req_fire &&
        error_clear_wr &&
        bus.req_wdata[2];

    assign clear_frame_error =
        req_fire &&
        error_clear_wr &&
        bus.req_wdata[3];

    always_ff @(posedge clk) begin
        if (rst) begin
            rx_overrun_q <= 1'b0;
            frame_error_q <= 1'b0;
        end else begin

            // New errors take priority over software clears
            if (rx_overrun_event)
                rx_overrun_q <= 1'b1;
            else if (clear_overrun)
                rx_overrun_q <= 1'b0;

            if (frame_error)
                frame_error_q <= 1'b1;
            else if (clear_frame_error)
                frame_error_q <= 1'b0;
        end
    end

    // --------------------------------------------------------
    // Register accesses and bus responses
    // --------------------------------------------------------

    always_ff @(posedge clk) begin
        if (rst) begin
            rsp_valid_q <= 1'b0;
            rsp_rdata_q <= '0;
            rsp_err_q   <= 1'b0;
        end else begin

            // Retire the pending response
            if (rsp_fire)
                rsp_valid_q <= 1'b0;

            // Accept a new request
            if (req_fire) begin

                rsp_valid_q <= 1'b1;
                rsp_rdata_q <= '0;
                rsp_err_q   <= 1'b0;

                case (bus.req_addr)

                    TXDATA_ADDR: begin
                        if (!txdata_wr)
                            rsp_err_q <= 1'b1;
                    end

                    STATUS_ADDR: begin
                        if (bus.req_write)
                            rsp_err_q <= 1'b1;
                        else
                            rsp_rdata_q <= status_word;
                    end

                    RXDATA_ADDR: begin
                        if (bus.req_write ||
                            !rx_fifo_out_valid)
                            rsp_err_q <= 1'b1;
                        else
                            rsp_rdata_q <= {
                                24'b0,
                                rx_fifo_rd_data
                            };
                    end

                    ERROR_CLEAR_ADDR: begin
                        if (!error_clear_wr)
                            rsp_err_q <= 1'b1;
                    end

                    default: begin
                        rsp_err_q <= 1'b1;
                    end

                endcase
            end
        end
    end

endmodule
