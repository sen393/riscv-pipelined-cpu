module uart_subsys_tb;

    timeunit 1ns;
    timeprecision 1ps;

    // --------------------------------------------------------
    // Configuration
    // --------------------------------------------------------

    localparam int unsigned CLK_HZ          = 80_000_000;
    localparam int unsigned BAUD_RATE       = 115_200;
    localparam int unsigned FIFO_DEPTH      = 8;
    localparam int unsigned BRAM_DEPTH_WORDS = 1024;

    localparam logic [31:0] BRAM_BASE_ADDR = 32'h0000_0000;
    localparam logic [31:0] UART_BASE_ADDR = 32'h1000_0000;

    localparam realtime CLK_PERIOD = 12.5ns;

    // --------------------------------------------------------
    // Clock and reset
    // --------------------------------------------------------

    logic clk = 1'b0;
    logic rst = 1'b1;

    always #(CLK_PERIOD / 2.0) clk = ~clk;

    // --------------------------------------------------------
    // Interfaces
    // --------------------------------------------------------

    mem_bus_if cpu_bus (
        .clk (clk),
        .rst (rst)
    );

    mem_bus_if bram_bus (
        .clk (clk),
        .rst (rst)
    );

    mem_bus_if uart_bus (
        .clk (clk),
        .rst (rst)
    );

    uart_serial_if serial_if (
        .clk (clk),
        .rst (rst)
    );

    // --------------------------------------------------------
    // Data bus router
    // --------------------------------------------------------

    data_bus_router #(
        .BRAM_BASE_ADDR   (BRAM_BASE_ADDR),
        .BRAM_DEPTH_WORDS (BRAM_DEPTH_WORDS),
        .UART_BASE_ADDR   (UART_BASE_ADDR)
    ) u_data_bus_router (
        .clk      (clk),
        .rst      (rst),

        .cpu_bus  (cpu_bus),
        .bram_bus (bram_bus),
        .uart_bus (uart_bus)
    );

    // --------------------------------------------------------
    // Data BRAM
    // --------------------------------------------------------

    bram_adapter #(
        .DEPTH_WORDS (BRAM_DEPTH_WORDS),
        .BASE_ADDR   (BRAM_BASE_ADDR),
        .INIT_FILE   (""),
        .READ_ONLY   (1'b0)
    ) u_dmem (
        .clk (clk),
        .rst (rst),

        .bus (bram_bus)
    );

    // --------------------------------------------------------
    // UART peripheral
    // --------------------------------------------------------

    uart_mmio #(
        .CLK_HZ     (CLK_HZ),
        .BAUD_RATE  (BAUD_RATE),
        .FIFO_DEPTH (FIFO_DEPTH),
        .BASE_ADDR  (UART_BASE_ADDR)
    ) u_uart (
        .clk     (clk),
        .rst     (rst),

        .bus     (uart_bus),

        .uart_rx (serial_if.rx),
        .uart_tx (serial_if.tx)
    );

    // --------------------------------------------------------
    // Temporary testbench initialization
    // --------------------------------------------------------

    initial begin

        cpu_bus.req_valid = 1'b0;
        cpu_bus.req_addr  = '0;
        cpu_bus.req_write = 1'b0;
        cpu_bus.req_wdata = '0;
        cpu_bus.req_wstrb = '0;
        cpu_bus.rsp_ready = 1'b0;

        repeat (5) @(posedge clk);
        @(negedge clk);
        rst = 1'b0;

        // Temporary reset sanity check
        repeat (2) @(negedge clk);

        if (serial_if.tx !== 1'b1)
            $fatal(1, "UART TX is not idle after reset");

        if (cpu_bus.req_ready !== 1'b1)
            $fatal(1, "Bus is not ready after reset");

        if (cpu_bus.rsp_valid !== 1'b0)
            $fatal(1, "Unexpected pending bus response");

        $display("[TB] Subsystem reset sanity check passed");
        $finish;

    end

endmodule

