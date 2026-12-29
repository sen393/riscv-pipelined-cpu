class uart_mmio_test extends uart_subsys_base_test;

    `uvm_component_utils(uart_mmio_test)

    // --------------------------------------------------------
    // Constructor
    // --------------------------------------------------------

    function new(
        string name = "uart_mmio_test",
        uvm_component parent = null
    );
        super.new(name, parent);
    endfunction

    // --------------------------------------------------------
    // Execute and check bus access
    // --------------------------------------------------------

    task check_access(
        bit [31:0] addr,
        bit        write,
        bit [31:0] wdata,
        bit [3:0]  wstrb,
        bit        expected_err,
        logic [31:0] expected_data = '0,
        int unsigned rsp_stall_cycles = 0
    );

        mem_bus_item tr;

        bus_access(
            addr,
            write,
            wdata,
            wstrb,
            tr,
            rsp_stall_cycles
        );

        if (tr.reset_aborted) begin

            `uvm_fatal("UART_MMIO_TEST",
                "Unexpected reset-aborted transaction")

        end

        if (tr.rsp_err !== expected_err) begin

            `uvm_error("UART_MMIO_TEST",
                $sformatf(
                    "Error mismatch at 0x%08h: expected=%b actual=%b",
                    addr,
                    expected_err,
                    tr.rsp_err
                ))

        end

        if (tr.rdata !== expected_data) begin

            `uvm_error("UART_MMIO_TEST",
                $sformatf(
                    "Data mismatch at 0x%08h: expected=0x%08h actual=0x%08h",
                    addr,
                    expected_data,
                    tr.rdata
                ))

        end

    endtask

    // --------------------------------------------------------
    // Test scenario
    // --------------------------------------------------------

    virtual task run_scenario();

        logic [31:0] uart_base;
        logic [31:0] bram_base;
        logic [31:0] bram_last;
        logic [31:0] bram_end;

        realtime bit_period;

        uart_base = env.scoreboard.uart_base_addr;
        bram_base = env.scoreboard.bram_base_addr;

        bram_end = bram_base +
                   4 * env.scoreboard.bram_depth_words;

        bram_last = bram_end - 4;

        bit_period = 1s / real'(env.serial_agent.baud_rate);

        // ----------------------------------------------------
        // 1. Valid UART register reads
        // ----------------------------------------------------

        // STATUS read with response backpressure
        check_access(
            uart_base + 32'h4,
            1'b0, '0, '0,
            1'b0, 32'h0000_0011,
            5
        );

        // ----------------------------------------------------
        // 2. Invalid UART register permissions
        // ----------------------------------------------------

        // TXDATA is write-only
        check_access(
            uart_base,
            1'b0, '0, '0,
            1'b1
        );

        // STATUS is read-only
        check_access(
            uart_base + 32'h4,
            1'b1, 32'hFFFF_FFFF, 4'b1111,
            1'b1
        );

        // RXDATA is read-only
        check_access(
            uart_base + 32'h8,
            1'b1, 32'h0000_00AB, 4'b0001,
            1'b1
        );

        // ERROR_CLEAR is write-only
        check_access(
            uart_base + 32'hC,
            1'b0, '0, '0,
            1'b1
        );

        // ----------------------------------------------------
        // 3. UART write strobes
        // ----------------------------------------------------

        // TXDATA write without byte lane 0
        check_access(
            uart_base,
            1'b1, 32'h1234_5678, 4'b1110,
            1'b1
        );

        // TXDATA write with no strobes
        check_access(
            uart_base,
            1'b1, 32'h0000_00AB, 4'b0000,
            1'b1
        );

        // ERROR_CLEAR without byte lane 0
        check_access(
            uart_base + 32'hC,
            1'b1, 32'h0000_000C, 4'b0010,
            1'b1
        );

        // Valid ERROR_CLEAR write
        check_access(
            uart_base + 32'hC,
            1'b1, 32'h0000_000C, 4'b0001,
            1'b0
        );

        // ----------------------------------------------------
        // 4. Invalid UART register offsets
        // ----------------------------------------------------

        check_access(
            uart_base + 32'h1,
            1'b0, '0, '0,
            1'b1
        );

        check_access(
            uart_base + 32'h5,
            1'b1, '0, 4'b1111,
            1'b1
        );

        // Last byte inside UART address region
        check_access(
            uart_base + 32'hF,
            1'b0, '0, '0,
            1'b1
        );

        // ----------------------------------------------------
        // 5. BRAM full-word write and read
        // ----------------------------------------------------

        check_access(
            bram_base,
            1'b1, 32'h1122_3344, 4'b1111,
            1'b0
        );

        check_access(
            bram_base,
            1'b0, '0, '0,
            1'b0, 32'h1122_3344,
            3
        );

        // ----------------------------------------------------
        // 6. BRAM partial write
        // ----------------------------------------------------

        check_access(
            bram_base,
            1'b1, 32'hAABB_CCDD, 4'b1010,
            1'b0
        );

        check_access(
            bram_base,
            1'b0, '0, '0,
            1'b0, 32'hAA22_CC44
        );

        // ----------------------------------------------------
        // 7. BRAM upper address boundary
        // ----------------------------------------------------

        check_access(
            bram_last,
            1'b1, 32'hDEAD_BEEF, 4'b1111,
            1'b0
        );

        // Write to the highest byte address
        check_access(
            bram_last + 32'h3,
            1'b1, 32'h1200_0000, 4'b1000,
            1'b0
        );

        check_access(
            bram_last,
            1'b0, '0, '0,
            1'b0, 32'h12AD_BEEF
        );

        // Check first word was not modified
        check_access(
            bram_base,
            1'b0, '0, '0,
            1'b0, 32'hAA22_CC44
        );

        // ----------------------------------------------------
        // 8. Unmapped address accesses
        // ----------------------------------------------------

        // First byte outside BRAM
        check_access(
            bram_end,
            1'b0, '0, '0,
            1'b1, '0,
            7
        );

        check_access(
            uart_base - 32'h1,
            1'b0, '0, '0,
            1'b1
        );

        check_access(
            uart_base + 32'h10,
            1'b1, 32'hABCD_EF12, 4'b1111,
            1'b1
        );

        // ----------------------------------------------------
        // 9. Verify illegal accesses had no UART side effects
        // ----------------------------------------------------

        #(11.0 * bit_period);

        check_access(
            uart_base + 32'h4,
            1'b0, '0, '0,
            1'b0, 32'h0000_0011
        );

        // ----------------------------------------------------
        // 10. Valid full-word TXDATA write
        // ----------------------------------------------------

        // Only the lowest byte should be transmitted
        check_access(
            uart_base,
            1'b1, 32'h1234_56A5, 4'b1111,
            1'b0
        );

        #(11.0 * bit_period);

        check_access(
            uart_base + 32'h4,
            1'b0, '0, '0,
            1'b0, 32'h0000_0011
        );

        `uvm_info("UART_MMIO_TEST",
            "MMIO test scenario complete",
            UVM_LOW)

    endtask

endclass

