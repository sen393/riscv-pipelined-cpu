`include "rvfi_macros.vh"

module rvfi_wrapper
    import riscv_pkg::*;
(
    input logic clock,
    input logic reset,

    `RVFI_OUTPUTS
);

    // --------------------------------------------------------
    // Memory interfaces
    // --------------------------------------------------------

    mem_bus_if imem (
        .clk (clock),
        .rst (reset)
    );

    mem_bus_if dmem (
        .clk (clock),
        .rst (reset)
    );

    // --------------------------------------------------------
    // Architectural retirement
    // --------------------------------------------------------

    retire_t rvfi;

    logic fetch_error;
    logic data_access_fault;

    // --------------------------------------------------------
    // Processor
    // --------------------------------------------------------

    riscv_core u_core (
        .clk               (clock),
        .rst               (reset),

        .imem              (imem),
        .dmem              (dmem),

        .rvfi              (rvfi),
        .fetch_error       (fetch_error),
        .data_access_fault (data_access_fault)
    );

    // --------------------------------------------------------
    // Symbolic instruction memory
    // --------------------------------------------------------

    formal_bus_memory u_imem (
        .clk       (clock),
        .rst       (reset),

        .req_valid (imem.req_valid),
        .req_ready (imem.req_ready),
        .req_addr  (imem.req_addr),
        .req_write (imem.req_write),
        .req_wdata (imem.req_wdata),
        .req_wstrb (imem.req_wstrb),

        .rsp_valid (imem.rsp_valid),
        .rsp_ready (imem.rsp_ready),
        .rsp_rdata (imem.rsp_rdata),
        .rsp_err   (imem.rsp_err)
    );

    // --------------------------------------------------------
    // Symbolic data memory
    // --------------------------------------------------------

    formal_bus_memory u_dmem (
        .clk       (clock),
        .rst       (reset),

        .req_valid (dmem.req_valid),
        .req_ready (dmem.req_ready),
        .req_addr  (dmem.req_addr),
        .req_write (dmem.req_write),
        .req_wdata (dmem.req_wdata),
        .req_wstrb (dmem.req_wstrb),

        .rsp_valid (dmem.rsp_valid),
        .rsp_ready (dmem.rsp_ready),
        .rsp_rdata (dmem.rsp_rdata),
        .rsp_err   (dmem.rsp_err)
    );

    // --------------------------------------------------------
    // RVFI adapter
    // --------------------------------------------------------

    rvfi_adapter u_rvfi_adapter (
        .rvfi (rvfi),
        .*
    );

endmodule

