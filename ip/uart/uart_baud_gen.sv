module uart_baud_gen #(
    parameter int unsigned CLK_HZ = 80_000_000,
    parameter int unsigned OVER_SAMPLING_RATE = 16,
    parameter int unsigned BAUD_RATE = 115_200
)(
    input  logic    clk,
    input  logic    rst,

    output logic    tick
);

    // --------------------------------------------------------
    // Localparams
    // --------------------------------------------------------

    localparam int unsigned TICK_HZ = OVER_SAMPLING_RATE * BAUD_RATE;
    localparam int unsigned DIVISOR = (CLK_HZ + TICK_HZ / 2) / TICK_HZ;
    localparam int COUNT_W = (DIVISOR > 1) ? $clog2(DIVISOR) : 1;
    localparam logic [COUNT_W-1:0] LAST_COUNT = COUNT_W'(DIVISOR - 1);
    
    // --------------------------------------------------------
    // Clock Divider
    // --------------------------------------------------------

    logic [COUNT_W-1:0] count_q;

    always_ff @(posedge clk) begin
        if (rst) begin
            count_q <= '0;
            tick  <= '0;
        end else if (count_q == LAST_COUNT) begin
            count_q <= '0;
            tick  <= 1'b1;
        end else begin
            count_q <= count_q + COUNT_W'(1'd1);
            tick  <= 1'b0;
        end
    end

endmodule

