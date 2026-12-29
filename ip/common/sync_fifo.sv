module sync_fifo #(
    parameter int unsigned DATA_W   = 8,
    parameter int unsigned DEPTH    = 8
)(
    input  logic    clk,
    input  logic    rst,

    input  logic    in_valid,
    output logic    in_ready,

    output logic    out_valid,
    input  logic    out_ready,

    input  logic [DATA_W-1:0]   wr_data,
    output logic [DATA_W-1:0]   rd_data,

    output logic    full,
    output logic    empty
);

    // --------------------------------------------------------
    // Localparams & Definitions
    // --------------------------------------------------------

    localparam int unsigned PTR_W = (DEPTH > 1) ?
        $clog2(DEPTH) : 1;
    localparam logic [PTR_W-1:0] LAST_ADDR = PTR_W'(DEPTH-1);

    logic [DATA_W-1:0] mem [DEPTH];

    logic [PTR_W:0] wr_ptr_q;
    logic [PTR_W:0] rd_ptr_q;

    logic enq_fire;
    logic deq_fire;

    assign enq_fire = in_valid && in_ready;
    assign deq_fire = out_valid && out_ready;

    // --------------------------------------------------------
    // Full & Empty Conditions
    // --------------------------------------------------------
    
    assign empty = wr_ptr_q == rd_ptr_q;
    assign full  = (wr_ptr_q[PTR_W-1:0] == rd_ptr_q[PTR_W-1:0]) &&
        (wr_ptr_q[PTR_W] != rd_ptr_q[PTR_W]);

    assign in_ready  = !rst && (!full || deq_fire);
    assign out_valid = !rst && !empty;
    
    // --------------------------------------------------------
    // Sync Writes and Comb Read
    // --------------------------------------------------------
    
    assign rd_data = mem[rd_ptr_q[PTR_W-1:0]];

    always_ff @(posedge clk) begin
        if (rst) begin
            wr_ptr_q <= '0;
            rd_ptr_q <= '0;
        end else begin
            if (enq_fire) begin
                mem[wr_ptr_q[PTR_W-1:0]] <= wr_data;

                if (wr_ptr_q[PTR_W-1:0] == LAST_ADDR) begin
                    wr_ptr_q <= {~wr_ptr_q[PTR_W], {PTR_W{1'b0}}};
                end else
                    wr_ptr_q <= wr_ptr_q + 1'b1;
            end
            if (deq_fire) begin
                if (rd_ptr_q[PTR_W-1:0] == LAST_ADDR) begin
                    rd_ptr_q <= {~rd_ptr_q[PTR_W], {PTR_W{1'b0}}};
                end else
                    rd_ptr_q <= rd_ptr_q + 1'b1;
            end
        end
    end

endmodule
