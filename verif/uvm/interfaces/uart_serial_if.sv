interface uart_serial_if (
    input logic clk,
    input logic rst
);

    timeunit 1ns;
    timeprecision 1ps;

    // Signal directions relative to the DUT
    logic rx = 1'b1;
    logic tx;

endinterface
