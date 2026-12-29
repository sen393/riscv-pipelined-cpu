module processor_uart_tb;

    timeunit 1ns;
    timeprecision 1ps;

    import riscv_pkg::*;

    // --------------------------------------------------------
    // Configuration
    // --------------------------------------------------------

    localparam int unsigned CLK_HZ    = 80_000_000;
    localparam int unsigned BAUD_RATE = 115_200;
    localparam int unsigned NUM_BYTES = 5;

    localparam logic [31:0] UART_BASE_ADDR = 32'h1000_0000;

    localparam realtime CLK_PERIOD = 12.5ns;
    localparam realtime BIT_PERIOD =
        1s / real'(BAUD_RATE);

    localparam logic [7:0] TEST_BYTES [0:NUM_BYTES-1] = '{
        8'h00,
        8'hFF,
        8'h55,
        8'hA5,
        8'h7E
    };

    // --------------------------------------------------------
    // Signals
    // --------------------------------------------------------

    logic clk = 1'b0;
    logic rst = 1'b1;

    logic uart_rx = 1'b1;
    logic uart_tx;

    retire_t rvfi;

    logic fetch_error;
    logic data_access_fault;

    int unsigned rx_reads  = 0;
    int unsigned tx_writes = 0;

    always #(CLK_PERIOD / 2.0) clk = ~clk;

    // --------------------------------------------------------
    // DUT
    // --------------------------------------------------------

    riscv_system #(
        .IMEM_DEPTH_WORDS (256),
        .DMEM_DEPTH_WORDS (256),

        .IMEM_INIT_FILE (
            "../verif/programs/uart_transform.hex"
        ),

        .CLK_HZ          (CLK_HZ),
        .UART_BAUD_RATE  (BAUD_RATE),
        .UART_BASE_ADDR  (UART_BASE_ADDR)
    ) dut (
        .clk               (clk),
        .rst               (rst),

        .rvfi              (rvfi),

        .fetch_error       (fetch_error),
        .data_access_fault (data_access_fault),

        .uart_rx           (uart_rx),
        .uart_tx           (uart_tx)
    );

    // --------------------------------------------------------
    // Generate UART RX frame
    // --------------------------------------------------------

    task automatic send_byte(logic [7:0] data);

        uart_rx = 1'b0;
        #(BIT_PERIOD);

        for (int i = 0; i < 8; i++) begin

            uart_rx = data[i];
            #(BIT_PERIOD);

        end

        uart_rx = 1'b1;
        #(BIT_PERIOD);

    endtask

    // --------------------------------------------------------
    // Decode UART TX frame
    // --------------------------------------------------------

    task automatic receive_byte(
        output logic [7:0] data
    );

        wait (uart_tx === 1'b1);
        @(negedge uart_tx);

        #(BIT_PERIOD / 2.0);

        if (uart_tx !== 1'b0)
            $fatal(1, "[TB] Invalid TX start bit");

        for (int i = 0; i < 8; i++) begin

            #(BIT_PERIOD);

            data[i] = uart_tx;

        end

        #(BIT_PERIOD);

        if (uart_tx !== 1'b1)
            $fatal(1, "[TB] Invalid TX stop bit");

    endtask

    // --------------------------------------------------------
    // Monitor processor errors and MMIO activity
    // --------------------------------------------------------

    always @(posedge clk) begin

        if (!rst) begin

            if (fetch_error)
                $fatal(1, "[TB] Instruction fetch error");

            if (data_access_fault)
                $fatal(1, "[TB] Data access fault");

            if (rvfi.valid && rvfi.trap)
                $fatal(1, "[TB] Unexpected processor trap");

            if (dut.dmem_bus.req_valid &&
                dut.dmem_bus.req_ready) begin

                if (!dut.dmem_bus.req_write &&
                    dut.dmem_bus.req_addr ==
                    UART_BASE_ADDR + 32'h8) begin

                    rx_reads++;

                end

                if (dut.dmem_bus.req_write &&
                    dut.dmem_bus.req_addr ==
                    UART_BASE_ADDR) begin

                    tx_writes++;

                end

            end

        end

    end

    // --------------------------------------------------------
    // Test sequence
    // --------------------------------------------------------

    initial begin

        repeat (5) @(posedge clk);
        @(negedge clk);
        rst = 1'b0;

        // Allow processor to enter polling loop
        repeat (20) @(negedge clk);

        fork

            // Host transmit thread
            begin

                for (int i = 0; i < NUM_BYTES; i++) begin

                    $display(
                        "[HOST] Sending 0x%02h",
                        TEST_BYTES[i]
                    );

                    send_byte(TEST_BYTES[i]);

                end

            end

            // Host receive thread
            begin

                logic [7:0] received;
                logic [7:0] expected;

                for (int i = 0; i < NUM_BYTES; i++) begin

                    expected = TEST_BYTES[i] ^ 8'hFF;

                    receive_byte(received);

                    if (received !== expected) begin

                        $fatal(
                            1,
                            "[TB] Expected 0x%02h, received 0x%02h",
                            expected,
                            received
                        );

                    end

                    $display(
                        "[HOST] Received 0x%02h: PASS",
                        received
                    );

                end

            end

        join

        // Allow final stop bit to complete
        #(2.0 * BIT_PERIOD);

        if (rx_reads != NUM_BYTES)
            $fatal(1, "[TB] Incorrect RXDATA read count");

        if (tx_writes != NUM_BYTES)
            $fatal(1, "[TB] Incorrect TXDATA write count");

        $display("[TB] RXDATA reads:  %0d", rx_reads);
        $display("[TB] TXDATA writes: %0d", tx_writes);

        $display("[TB] PROCESSOR UART TEST PASSED");

        $finish;

    end

    // --------------------------------------------------------
    // Watchdog
    // --------------------------------------------------------

    initial begin

        #2ms;

        $fatal(1, "[TB] Processor UART test timed out");

    end

endmodule

