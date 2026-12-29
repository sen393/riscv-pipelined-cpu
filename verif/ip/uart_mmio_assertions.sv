module uart_mmio_assertions #(
    parameter logic [31:0] BASE_ADDR = 32'h1000_0000
)(
    input logic clk,
    input logic rst,

    // Accepted bus request
    input logic        req_fire,
    input logic        req_write,
    input logic [31:0] req_addr,
    input logic [31:0] req_wdata,
    input logic [3:0]  req_wstrb,

    // TX FIFO
    input logic tx_fifo_in_valid,
    input logic tx_fifo_in_ready,
    input logic tx_fifo_full,
    input logic tx_fifo_empty,

    // RX FIFO
    input logic rx_fifo_in_ready,
    input logic rx_fifo_out_valid,
    input logic rx_fifo_out_ready,
    input logic rx_fifo_full,
    input logic rx_fifo_empty,

    // Receiver events
    input logic rx_valid,
    input logic frame_error,

    // Sticky error flags
    input logic rx_overrun_q,
    input logic frame_error_q
);

    logic tx_write;
    logic rx_read;
    logic error_clear_access;

    logic rx_drop;
    logic clear_overrun;
    logic clear_frame_error;

    assign tx_write =
        req_fire &&
        req_write &&
        (req_addr == BASE_ADDR) &&
        req_wstrb[0];

    assign rx_read =
        req_fire &&
        !req_write &&
        (req_addr == BASE_ADDR + 32'h8);

    assign error_clear_access =
        req_fire &&
        req_write &&
        (req_addr == BASE_ADDR + 32'hC) &&
        req_wstrb[0];

    assign rx_drop =
        rx_valid && !rx_fifo_in_ready;

    assign clear_overrun =
        error_clear_access && req_wdata[2];

    assign clear_frame_error =
        error_clear_access && req_wdata[3];

    // --------------------------------------------------------
    // TX enqueue occurs only on accepted TXDATA write
    // --------------------------------------------------------

    a_tx_enqueue: assert property (
        @(posedge clk)
        disable iff (rst !== 1'b0)

        (tx_fifo_in_valid && tx_fifo_in_ready) == tx_write

    ) else $fatal(1,
        "[UART_ASSERT] %m: Incorrect TX enqueue");

    // --------------------------------------------------------
    // RX dequeue occurs only on accepted RXDATA read
    // --------------------------------------------------------

    a_rx_dequeue: assert property (
        @(posedge clk)
        disable iff (rst !== 1'b0)

        rx_fifo_out_ready == rx_read

    ) else $fatal(1,
        "[UART_ASSERT] %m: Incorrect RX dequeue control");

    // --------------------------------------------------------
    // FIFO flag consistency
    // --------------------------------------------------------

    a_fifo_flags: assert property (
        @(posedge clk)
        disable iff (rst !== 1'b0)

        !(tx_fifo_full && tx_fifo_empty) &&
        !(rx_fifo_full && rx_fifo_empty)

    ) else $fatal(1,
        "[UART_ASSERT] %m: FIFO both full and empty");

    // --------------------------------------------------------
    // Full RX FIFO can accept data during dequeue
    // --------------------------------------------------------

    a_rx_full_ready: assert property (
        @(posedge clk)
        disable iff (rst !== 1'b0)

        rx_fifo_full |->
        (
            rx_fifo_in_ready ==
            (rx_fifo_out_valid && rx_fifo_out_ready)
        )

    ) else $fatal(1,
        "[UART_ASSERT] %m: Incorrect full RX FIFO readiness");

    // --------------------------------------------------------
    // Invalid frame must not produce valid data
    // --------------------------------------------------------

    a_rx_event_exclusive: assert property (
        @(posedge clk)
        disable iff (rst !== 1'b0)

        !(rx_valid && frame_error)

    ) else $fatal(1,
        "[UART_ASSERT] %m: Valid data and framing error together");

    // --------------------------------------------------------
    // RX overrun update and priority
    // --------------------------------------------------------

    a_overrun_update: assert property (
        @(posedge clk)
        disable iff (rst !== 1'b0)

        (rx_drop || clear_overrun)
        |=>
        (rx_overrun_q == $past(rx_drop))

    ) else $fatal(1,
        "[UART_ASSERT] %m: Incorrect overrun update");

    a_overrun_hold: assert property (
        @(posedge clk)
        disable iff (rst !== 1'b0)

        (!rx_drop && !clear_overrun)
        |=>
        $stable(rx_overrun_q)

    ) else $fatal(1,
        "[UART_ASSERT] %m: Overrun flag changed unexpectedly");

    // --------------------------------------------------------
    // Framing error update and priority
    // --------------------------------------------------------

    a_frame_error_update: assert property (
        @(posedge clk)
        disable iff (rst !== 1'b0)

        (frame_error || clear_frame_error)
        |=>
        (frame_error_q == $past(frame_error))

    ) else $fatal(1,
        "[UART_ASSERT] %m: Incorrect framing error update");

    a_frame_error_hold: assert property (
        @(posedge clk)
        disable iff (rst !== 1'b0)

        (!frame_error && !clear_frame_error)
        |=>
        $stable(frame_error_q)

    ) else $fatal(1,
        "[UART_ASSERT] %m: Framing error changed unexpectedly");

    // --------------------------------------------------------
    // Reset state
    // --------------------------------------------------------

    a_reset_state: assert property (
        @(posedge clk)

        rst |=>
        (
            tx_fifo_empty &&
            rx_fifo_empty &&
            !rx_overrun_q &&
            !frame_error_q
        )

    ) else $fatal(1,
        "[UART_ASSERT] %m: Incorrect UART reset state");

    // --------------------------------------------------------
    // Targeted event coverage
    // --------------------------------------------------------

    c_rx_full_exchange: cover property (
        @(posedge clk)
        disable iff (rst !== 1'b0)

        rx_fifo_full &&
        rx_valid &&
        rx_fifo_out_valid &&
        rx_fifo_out_ready
    );

    c_overrun_clear_collision: cover property (
        @(posedge clk)
        disable iff (rst !== 1'b0)

        rx_drop && clear_overrun
    );

    c_frame_error_clear_collision: cover property (
        @(posedge clk)
        disable iff (rst !== 1'b0)

        frame_error && clear_frame_error
    );

endmodule

bind uart_mmio uart_mmio_assertions #(
    .BASE_ADDR(BASE_ADDR)
) u_mmio_assertions (

    .clk                (clk),
    .rst                (rst),

    .req_fire           (bus.req_valid && bus.req_ready),
    .req_write          (bus.req_write),
    .req_addr           (bus.req_addr),
    .req_wdata          (bus.req_wdata),
    .req_wstrb          (bus.req_wstrb),

    .tx_fifo_in_valid   (tx_fifo_in_valid),
    .tx_fifo_in_ready   (tx_fifo_in_ready),
    .tx_fifo_full       (tx_fifo_full),
    .tx_fifo_empty      (tx_fifo_empty),

    .rx_fifo_in_ready   (rx_fifo_in_ready),
    .rx_fifo_out_valid  (rx_fifo_out_valid),
    .rx_fifo_out_ready  (rx_fifo_out_ready),
    .rx_fifo_full       (rx_fifo_full),
    .rx_fifo_empty      (rx_fifo_empty),

    .rx_valid           (rx_valid),
    .frame_error        (frame_error),

    .rx_overrun_q       (rx_overrun_q),
    .frame_error_q      (frame_error_q)
);

