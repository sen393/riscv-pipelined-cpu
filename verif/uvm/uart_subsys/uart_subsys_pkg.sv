package uart_subsys_pkg;

    timeunit 1ns;
    timeprecision 1ps;

    import uvm_pkg::*;
    import mem_bus_pkg::*;
    import uart_pkg::*;

    `include "uvm_macros.svh"

    `include "uart_subsys_scoreboard.sv"
    `include "uart_subsys_coverage.sv"
    `include "uart_subsys_env.sv"
    `include "uart_subsys_sequences.sv"
    `include "uart_subsys_base_test.sv"
    `include "uart_tx_test.sv"
    `include "uart_rx_test.sv"
    `include "uart_mmio_test.sv"
    `include "uart_error_test.sv"
    `include "uart_full_duplex_test.sv"
    `include "uart_reset_test.sv"
    `include "uart_random_test.sv"
    `include "uart_boundary_test.sv"

endpackage

