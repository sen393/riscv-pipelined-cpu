module data_bus_router #(
    parameter logic [31:0]  BRAM_BASE_ADDR   = 32'h0000_0000,
    parameter int unsigned  BRAM_DEPTH_WORDS = 1024,
    parameter logic [31:0]  UART_BASE_ADDR   = 32'h1000_0000
)(
    input logic clk,
    input logic rst,

    mem_bus_if.slave  cpu_bus,

    mem_bus_if.master bram_bus,
    mem_bus_if.master uart_bus
);

    // --------------------------------------------------------
    // FSM states
    // --------------------------------------------------------

    typedef enum logic [1:0] {
        ROUTE_IDLE,
        ROUTE_BRAM,
        ROUTE_UART,
        ROUTE_ERROR
    } state_e;

    state_e state_q;
    state_e req_route;

    // --------------------------------------------------------
    // Address decoding
    // --------------------------------------------------------

    logic bram_addr_hit;
    logic uart_addr_hit;

    assign bram_addr_hit =
        (cpu_bus.req_addr >= BRAM_BASE_ADDR) &&
        (((cpu_bus.req_addr - BRAM_BASE_ADDR) >> 2)
            < BRAM_DEPTH_WORDS);

    assign uart_addr_hit =
        (cpu_bus.req_addr >= UART_BASE_ADDR) &&
        ((cpu_bus.req_addr - UART_BASE_ADDR) < 32'd16);

    always_comb begin
        if (bram_addr_hit)
            req_route = ROUTE_BRAM;
        else if (uart_addr_hit)
            req_route = ROUTE_UART;
        else
            req_route = ROUTE_ERROR;
    end

    // --------------------------------------------------------
    // Upstream handshake
    // --------------------------------------------------------

    logic req_fire;
    logic rsp_fire;

    assign req_fire = cpu_bus.req_valid &&
                      cpu_bus.req_ready;

    assign rsp_fire = cpu_bus.rsp_valid &&
                      cpu_bus.rsp_ready;

    // --------------------------------------------------------
    // Request payload forwarding
    // --------------------------------------------------------

    assign bram_bus.req_addr  = cpu_bus.req_addr;
    assign bram_bus.req_write = cpu_bus.req_write;
    assign bram_bus.req_wdata = cpu_bus.req_wdata;
    assign bram_bus.req_wstrb = cpu_bus.req_wstrb;

    assign uart_bus.req_addr  = cpu_bus.req_addr;
    assign uart_bus.req_write = cpu_bus.req_write;
    assign uart_bus.req_wdata = cpu_bus.req_wdata;
    assign uart_bus.req_wstrb = cpu_bus.req_wstrb;

    // --------------------------------------------------------
    // Request and response routing
    // --------------------------------------------------------

    always_comb begin

        // Upstream defaults
        cpu_bus.req_ready = 1'b0;
        cpu_bus.rsp_valid = 1'b0;
        cpu_bus.rsp_rdata = '0;
        cpu_bus.rsp_err   = 1'b0;

        // Downstream defaults
        bram_bus.req_valid = 1'b0;
        bram_bus.rsp_ready = 1'b0;

        uart_bus.req_valid = 1'b0;
        uart_bus.rsp_ready = 1'b0;

        if (!rst) begin
            case (state_q)

                ROUTE_IDLE: begin
                    case (req_route)

                        ROUTE_BRAM: begin
                            bram_bus.req_valid = cpu_bus.req_valid;
                            cpu_bus.req_ready  = bram_bus.req_ready;
                        end

                        ROUTE_UART: begin
                            uart_bus.req_valid = cpu_bus.req_valid;
                            cpu_bus.req_ready  = uart_bus.req_ready;
                        end

                        ROUTE_ERROR: begin
                            cpu_bus.req_ready = 1'b1;
                        end

                        default: begin
                            cpu_bus.req_ready = 1'b0;
                        end

                    endcase
                end

                ROUTE_BRAM: begin
                    cpu_bus.rsp_valid = bram_bus.rsp_valid;
                    cpu_bus.rsp_rdata = bram_bus.rsp_rdata;
                    cpu_bus.rsp_err   = bram_bus.rsp_err;

                    bram_bus.rsp_ready = cpu_bus.rsp_ready;
                end

                ROUTE_UART: begin
                    cpu_bus.rsp_valid = uart_bus.rsp_valid;
                    cpu_bus.rsp_rdata = uart_bus.rsp_rdata;
                    cpu_bus.rsp_err   = uart_bus.rsp_err;

                    uart_bus.rsp_ready = cpu_bus.rsp_ready;
                end

                ROUTE_ERROR: begin
                    cpu_bus.rsp_valid = 1'b1;
                    cpu_bus.rsp_rdata = '0;
                    cpu_bus.rsp_err   = 1'b1;
                end

                default: begin
                    cpu_bus.req_ready = 1'b0;
                end

            endcase
        end
    end

    // --------------------------------------------------------
    // Router FSM
    // --------------------------------------------------------

    always_ff @(posedge clk) begin
        if (rst) begin
            state_q <= ROUTE_IDLE;
        end else begin
            case (state_q)

                ROUTE_IDLE: begin
                    if (req_fire)
                        state_q <= req_route;
                end

                ROUTE_BRAM,
                ROUTE_UART,
                ROUTE_ERROR: begin
                    if (rsp_fire)
                        state_q <= ROUTE_IDLE;
                end

                default: begin
                    state_q <= ROUTE_IDLE;
                end

            endcase
        end
    end

endmodule

