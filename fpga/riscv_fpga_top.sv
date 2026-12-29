module riscv_fpga_top
    import riscv_pkg::*;
(
    input  logic       clk,
    input  logic       rst,

    output logic [7:0] debug_data,
    output logic       test_done,
    output logic       fetch_error,
    output logic       data_access_fault,

    // UART serial interface
    input  logic       uart_rx,
    output logic       uart_tx
);

    clk_wiz_0 u_clk_wiz (
        .clk_in1  (clk),
        .reset    (rst),
        .clk_out1 (cpu_clk),
        .locked   (clk_locked)
    );
    
    // --------------------------------------------------------
    // CPU clock and reset
    // --------------------------------------------------------
    
    logic cpu_clk;
    logic clk_locked;
    
    logic reset_request;
    logic [1:0] reset_sync_q;
    logic cpu_rst;
    
    // Hold reset while the MMCM is not locked
    assign reset_request = rst || !clk_locked;
    
    // Asynchronous assertion, synchronous deassertion
    always_ff @(posedge cpu_clk or posedge reset_request) begin
        if (reset_request)
            reset_sync_q <= 2'b11;
        else
            reset_sync_q <= {reset_sync_q[0], 1'b0};
    end
    
    assign cpu_rst = reset_sync_q[1];
    // Observe processor retirement


    // --------------------------------------------------------
    // FPGA smoke-test result capture
    // --------------------------------------------------------

    retire_t rvfi;
    logic [7:0] result_q;

    logic core_fetch_error;
    logic core_data_access_fault;

    // Capture the result when LW x3, 0(x0) retires
    logic smoke_result_valid;

    assign smoke_result_valid =
        rvfi.valid &&
        !rvfi.trap &&
        (rvfi.pc_rdata == 32'h0000_000C) &&
        (rvfi.insn == 32'h0000_2183) &&
        (rvfi.rd_addr == 5'd3);

    always_ff @(posedge cpu_clk) begin
        if (cpu_rst) begin
            result_q          <= '0;
            test_done         <= 1'b0;
            fetch_error       <= 1'b0;
            data_access_fault <= 1'b0;
        end
        else begin
            if (smoke_result_valid) begin
                result_q  <= rvfi.rd_wdata[7:0];
                test_done <= 1'b1;
            end

            // Sticky error indicators
            if (core_fetch_error)
                fetch_error <= 1'b1;

            if (core_data_access_fault)
                data_access_fault <= 1'b1;
        end
    end

    assign debug_data = result_q;


    // --------------------------------------------------------
    // System init
    // --------------------------------------------------------

    riscv_system #(
        .IMEM_INIT_FILE ("bram_smoke.mem"),

        // UART configuration
        .CLK_HZ          (80_000_000),
        .UART_BAUD_RATE  (115_200),
        .UART_FIFO_DEPTH (8)
    ) u_system (
        .clk                (cpu_clk),
        .rst                (cpu_rst),

        .rvfi               (rvfi),
        .fetch_error        (core_fetch_error),
        .data_access_fault  (core_data_access_fault),

        .uart_rx            (uart_rx),
        .uart_tx            (uart_tx)
    );

endmodule
