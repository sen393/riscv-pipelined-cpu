module uart_rx (
    input  logic       clk,
    input  logic       rst,

    input  logic       rx,
    input  logic       tick,

    output logic       rx_valid,
    output logic [7:0] rx_data,
    output logic       frame_error
);

    // --------------------------------------------------------
    // Sampling timing
    // --------------------------------------------------------

    localparam logic [3:0] SAMPLE_A = 4'd7;
    localparam logic [3:0] SAMPLE_B = 4'd8;
    localparam logic [3:0] SAMPLE_C = 4'd9;
    localparam logic [3:0] LAST_TICK = 4'd15;

    // --------------------------------------------------------
    // Asynchronous input synchronizer
    // --------------------------------------------------------

    (* ASYNC_REG = "TRUE" *) logic rx_meta_q;
    (* ASYNC_REG = "TRUE" *) logic rx_sync_q;

    always_ff @(posedge clk) begin
        if (rst) begin
            rx_meta_q <= 1'b1;
            rx_sync_q <= 1'b1;
        end else begin
            rx_meta_q <= rx;
            rx_sync_q <= rx_meta_q;
        end
    end

    // --------------------------------------------------------
    // FSM states and frame regs
    // --------------------------------------------------------

    typedef enum logic [2:0] {
        RX_IDLE,
        RX_START,
        RX_DATA,
        RX_STOP,
        RX_WAIT_HIGH
    } state_e;

    state_e state_q;

    logic [3:0] tick_count_q;
    logic [7:0] data_q;
    logic [2:0] bit_q;

    // --------------------------------------------------------
    // Majority voting
    // --------------------------------------------------------

    logic sample_a_q;
    logic sample_b_q;
    logic sampled_bit;

    assign sampled_bit = (sample_a_q & sample_b_q) |
                         (sample_a_q & rx_sync_q)  |
                         (sample_b_q & rx_sync_q);

    // --------------------------------------------------------
    // Receiver state machine
    // --------------------------------------------------------

    always_ff @(posedge clk) begin
        if (rst) begin
            state_q      <= RX_IDLE;
            data_q       <= '0;
            tick_count_q <= '0;
            bit_q        <= '0;

            sample_a_q   <= '0;
            sample_b_q   <= '0;

            rx_valid     <= 1'b0;
            rx_data      <= '0;
            frame_error  <= 1'b0;

        end else begin

            rx_valid    <= 1'b0;
            frame_error <= 1'b0;

            if (tick) begin

                // Capture the first two majority samples
                if ((state_q == RX_START) ||
                    (state_q == RX_DATA)  ||
                    (state_q == RX_STOP)) begin

                    if (tick_count_q == SAMPLE_A)
                        sample_a_q <= rx_sync_q;

                    if (tick_count_q == SAMPLE_B)
                        sample_b_q <= rx_sync_q;
                end

                case (state_q)

                    RX_IDLE: begin
                        tick_count_q <= '0;
                        bit_q        <= '0;

                        if (!rx_sync_q) begin
                            state_q      <= RX_START;
                            tick_count_q <= 4'd1;
                        end
                    end

                    RX_START: begin
                        tick_count_q <= tick_count_q + 4'd1;

                        // Reject an invalid start bit
                        if ((tick_count_q == SAMPLE_C) &&
                            sampled_bit) begin

                            tick_count_q <= '0;
                            state_q      <= RX_IDLE;

                        end else if (tick_count_q == LAST_TICK) begin
                            state_q <= RX_DATA;
                        end
                    end

                    RX_DATA: begin
                        tick_count_q <= tick_count_q + 4'd1;

                        // Store the majority-voted data bit
                        if (tick_count_q == SAMPLE_C)
                            data_q[bit_q] <= sampled_bit;

                        // Proceed to the next bit
                        if (tick_count_q == LAST_TICK) begin
                            if (bit_q == 3'd7)
                                state_q <= RX_STOP;
                            else
                                bit_q <= bit_q + 3'd1;
                        end
                    end

                    RX_STOP: begin
                        tick_count_q <= tick_count_q + 4'd1;

                        if (tick_count_q == SAMPLE_C) begin
                            tick_count_q <= '0;

                            if (sampled_bit) begin
                                rx_data  <= data_q;
                                rx_valid <= 1'b1;
                                state_q  <= RX_IDLE;
                            end else begin
                                frame_error <= 1'b1;
                                state_q     <= RX_WAIT_HIGH;
                            end
                        end
                    end

                    RX_WAIT_HIGH: begin
                        tick_count_q <= '0;

                        if (rx_sync_q)
                            state_q <= RX_IDLE;
                    end

                    default: begin
                        state_q      <= RX_IDLE;
                        tick_count_q <= '0;
                        bit_q        <= '0;
                        data_q       <= '0;
                    end

                endcase
            end
        end
    end

endmodule

