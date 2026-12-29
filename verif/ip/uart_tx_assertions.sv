module uart_tx_assertions #(
    parameter int unsigned CLK_HZ    = 80_000_000,
    parameter int unsigned BAUD_RATE = 115_200
)(
    input logic       clk,
    input logic       rst,

    input logic       tx_valid,
    input logic       tx_ready,
    input logic [7:0] tx_data,

    input logic       tx
);

    localparam int unsigned CLKS_PER_BIT =
        (CLK_HZ + BAUD_RATE / 2) / BAUD_RATE;

    // --------------------------------------------------------
    // Complete 8N1 frame timing and data
    // --------------------------------------------------------

    property p_tx_frame;

        logic [7:0] payload;

        @(posedge clk)
        disable iff (rst !== 1'b0)

        (tx_valid && tx_ready, payload = tx_data)

        |=>

        (tx == 1'b0)       [*CLKS_PER_BIT] ##1
        (tx == payload[0]) [*CLKS_PER_BIT] ##1
        (tx == payload[1]) [*CLKS_PER_BIT] ##1
        (tx == payload[2]) [*CLKS_PER_BIT] ##1
        (tx == payload[3]) [*CLKS_PER_BIT] ##1
        (tx == payload[4]) [*CLKS_PER_BIT] ##1
        (tx == payload[5]) [*CLKS_PER_BIT] ##1
        (tx == payload[6]) [*CLKS_PER_BIT] ##1
        (tx == payload[7]) [*CLKS_PER_BIT] ##1
        (tx == 1'b1)       [*CLKS_PER_BIT];

    endproperty

    a_tx_frame: assert property (p_tx_frame)

        else $fatal(1,
            "[UART_ASSERT] %m: Incorrect TX frame or bit timing");

    // --------------------------------------------------------
    // Idle serial output
    // --------------------------------------------------------

    a_idle_high: assert property (
        @(posedge clk)
        disable iff (rst !== 1'b0)

        tx_ready |-> (tx == 1'b1)

    ) else $fatal(1,
        "[UART_ASSERT] %m: TX not high while idle");

    // --------------------------------------------------------
    // Reset serial output
    // --------------------------------------------------------

    a_reset_high: assert property (
        @(posedge clk)

        rst |=> (tx == 1'b1)

    ) else $fatal(1,
        "[UART_ASSERT] %m: TX not high after reset");

endmodule

bind uart_tx uart_tx_assertions #(
    .CLK_HZ    (CLK_HZ),
    .BAUD_RATE (BAUD_RATE)
) u_tx_assertions (

    .clk      (clk),
    .rst      (rst),

    .tx_valid (tx_valid),
    .tx_ready (tx_ready),
    .tx_data  (tx_data),

    .tx       (tx)
);

