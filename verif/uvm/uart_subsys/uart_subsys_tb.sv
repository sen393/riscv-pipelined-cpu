module uart_subsys_tb;

    timeunit 1ns;
    timeprecision 1ps;

    import uvm_pkg::*;
    import uart_subsys_pkg::*;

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
    logic rst;

    reset_if reset_ctrl (
        .clk(clk)
    );

    assign rst = reset_ctrl.rst;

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

    uart_boundary_if boundary_if (
        .rx_valid    (u_uart.rx_valid),
        .frame_error (u_uart.frame_error)
    );

    // --------------------------------------------------------
    // Memory bus protocol assertions
    // --------------------------------------------------------

    mem_bus_protocol_assertions u_cpu_bus_checks (
        .bus(cpu_bus)
    );

    mem_bus_protocol_assertions u_bram_bus_checks (
        .bus(bram_bus)
    );

    mem_bus_protocol_assertions u_uart_bus_checks (
        .bus(uart_bus)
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
    // Initial reset
    // --------------------------------------------------------

    initial begin
        reset_ctrl.pulse_reset(5);
    end

    // --------------------------------------------------------
    // UVM configuration and initialization
    // --------------------------------------------------------

    initial begin

        // Memory bus agent
        uvm_config_db#(virtual mem_bus_if)::set(
            null,
            "uvm_test_top.env.bus_agent",
            "vif",
            cpu_bus
        );

        // UART serial agent
        uvm_config_db#(virtual uart_serial_if)::set(
            null,
            "uvm_test_top.env.serial_agent",
            "vif",
            serial_if
        );

        uvm_config_db#(int unsigned)::set(
            null,
            "uvm_test_top.env.serial_agent",
            "baud_rate",
            BAUD_RATE
        );

        // Scoreboard
        uvm_config_db#(virtual mem_bus_if)::set(
            null,
            "uvm_test_top.env.scoreboard",
            "vif",
            cpu_bus
        );

        uvm_config_db#(logic [31:0])::set(
            null,
            "uvm_test_top.env.*",
            "uart_base_addr",
            UART_BASE_ADDR
        );

        uvm_config_db#(logic [31:0])::set(
            null,
            "uvm_test_top.env.*",
            "bram_base_addr",
            BRAM_BASE_ADDR
        );

        uvm_config_db#(int unsigned)::set(
            null,
            "uvm_test_top.env.*",
            "bram_depth_words",
            BRAM_DEPTH_WORDS
        );

        uvm_config_db#(int unsigned)::set(
            null,
            "uvm_test_top.env.scoreboard",
            "fifo_depth",
            FIFO_DEPTH
        );

        uvm_config_db#(virtual reset_if)::set(
            null,
            "uvm_test_top",
            "reset_vif",
            reset_ctrl
        );

        uvm_config_db#(virtual uart_boundary_if)::set(
            null,
            "uvm_test_top",
            "boundary_vif",
            boundary_if
        );

        run_test();

    end

    // --------------------------------------------------------
    // Simulation watchdog
    // --------------------------------------------------------

    initial begin

        #20ms;

        $fatal(1, "UART subsystem simulation timed out");

    end

endmodule

