interface reset_if (
    input logic clk
);

    timeunit 1ns;
    timeprecision 1ps;

    logic rst = 1'b1;

    task automatic pulse_reset(
        int unsigned cycles = 5
    );

        @(negedge clk);
        rst <= 1'b1;

        repeat (cycles) @(posedge clk);

        @(negedge clk);
        rst <= 1'b0;

    endtask

endinterface

