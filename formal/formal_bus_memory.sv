module formal_bus_memory (
    input  wire        clk,
    input  wire        rst,

    // Request channel
    input  wire        req_valid,
    output wire        req_ready,
    input  wire [31:0] req_addr,
    input  wire        req_write,
    input  wire [31:0] req_wdata,
    input  wire [3:0]  req_wstrb,

    // Response channel
    output wire        rsp_valid,
    input  wire        rsp_ready,
    output wire [31:0] rsp_rdata,
    output wire        rsp_err
);

    // --------------------------------------------------------
    // Symbolic memory storage
    // --------------------------------------------------------

    localparam MAX_WORDS = 32;

    reg [29:0] tags_q [0:MAX_WORDS-1];
    reg [31:0] data_q [0:MAX_WORDS-1];

    reg [5:0] used_q;

    // Arbitrary initial value for a newly accessed word
    (* anyseq *) reg [31:0] fresh_word;

    // --------------------------------------------------------
    // Response registers
    // --------------------------------------------------------

    reg        rsp_pending_q;
    reg [31:0] rsp_data_q;

    assign req_ready = !rsp_pending_q && !rst;

    assign rsp_valid = rsp_pending_q && !rst;
    assign rsp_rdata = rsp_data_q;
    assign rsp_err   = 1'b0;

    wire req_fire = req_valid && req_ready;

    // --------------------------------------------------------
    // Address lookup
    // --------------------------------------------------------

    reg        hit;
    reg [4:0]  slot;

    integer i;

    always @* begin
        hit  = 1'b0;
        slot = used_q[4:0];

        for (i = 0; i < MAX_WORDS; i = i + 1) begin
            if ((i < used_q) &&
                (tags_q[i] == req_addr[31:2])) begin

                hit  = 1'b1;
                slot = i[4:0];

            end
        end
    end

    // --------------------------------------------------------
    // Read data and byte write merging
    // --------------------------------------------------------

    reg [31:0] word_before;
    reg [31:0] word_after;

    integer lane;

    always @* begin
        // Previously accessed address or new symbolic word
        word_before = hit ? data_q[slot] : fresh_word;

        word_after = word_before;

        // Preserve bytes that are not being written
        for (lane = 0; lane < 4; lane = lane + 1) begin
            if (req_wstrb[lane])
                word_after[8*lane +: 8] =
                    req_wdata[8*lane +: 8];
        end
    end

    // --------------------------------------------------------
    // Memory transactions
    // --------------------------------------------------------

    always @(posedge clk) begin
        if (rst) begin
            used_q        <= 0;
            rsp_pending_q <= 1'b0;
            rsp_data_q    <= 0;
        end
        else begin

            if (rsp_valid && rsp_ready)
                rsp_pending_q <= 1'b0;

            if (req_fire) begin

                // Ensure the bounded memory has not overflowed
                assert (hit || used_q < MAX_WORDS);

                if (hit || used_q < MAX_WORDS) begin

                    // Allocate a new word if necessary
                    if (!hit) begin
                        tags_q[slot] <= req_addr[31:2];
                        used_q       <= used_q + 6'd1;
                    end

                    // Preserve or update the memory word
                    data_q[slot] <= req_write
                                  ? word_after
                                  : word_before;

                    // Return data for reads
                    rsp_data_q <= req_write
                                 ? 32'b0
                                 : word_before;

                    rsp_pending_q <= 1'b1;
                end
            end
        end
    end

endmodule

