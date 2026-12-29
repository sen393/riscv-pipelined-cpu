class mem_bus_driver extends uvm_driver #(mem_bus_item);

    `uvm_component_utils(mem_bus_driver)

    virtual mem_bus_if vif;

    // --------------------------------------------------------
    // Constructor
    // --------------------------------------------------------

    function new(
        string name = "mem_bus_driver",
        uvm_component parent = null
    );
        super.new(name, parent);
    endfunction

    // --------------------------------------------------------
    // Build phase
    // --------------------------------------------------------

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);

        if (!uvm_config_db#(virtual mem_bus_if)::get(
            this, "", "vif", vif
        )) begin
            `uvm_fatal("MEM_BUS_DRV", "Virtual interface not found")
        end
    endfunction

    // --------------------------------------------------------
    // Run phase
    // --------------------------------------------------------

    task run_phase(uvm_phase phase);
        mem_bus_item tr;

        drive_idle();

        forever begin
            seq_item_port.get_next_item(tr);

            drive_transaction(tr);

            seq_item_port.item_done();
        end
    endtask

    // --------------------------------------------------------
    // Drive idle bus
    // --------------------------------------------------------

    function void drive_idle();

        vif.req_valid = 1'b0;
        vif.req_addr  = '0;
        vif.req_write = 1'b0;
        vif.req_wdata = '0;
        vif.req_wstrb = '0;
        vif.rsp_ready = 1'b0;

    endfunction

    // --------------------------------------------------------
    // Drive transaction
    // --------------------------------------------------------

    task drive_transaction(mem_bus_item tr);

        int unsigned stalled_cycles;

        tr.rdata         = 'x;
        tr.rsp_err       = 'x;
        tr.reset_aborted = 1'b0;

        // Wait until reset is deasserted
        do begin
            @(negedge vif.clk);
        end while (vif.rst !== 1'b0);

        // ----------------------------------------------------
        // Request channel
        // ----------------------------------------------------

        vif.req_addr  = tr.addr;
        vif.req_write = tr.write;
        vif.req_wdata = tr.wdata;
        vif.req_wstrb = tr.wstrb;
        vif.req_valid = 1'b1;

        // Wait for request acceptance
        do begin
            @(posedge vif.clk);

            if (vif.rst !== 1'b0) begin
                abort_transaction(tr);
                return;
            end

        end while (vif.req_ready !== 1'b1);

        // Request accepted
        @(negedge vif.clk);
        vif.req_valid = 1'b0;

        // ----------------------------------------------------
        // Response backpressure
        // ----------------------------------------------------

        if (tr.rsp_stall_cycles > 0) begin

            stalled_cycles = 0;

            while (stalled_cycles < tr.rsp_stall_cycles) begin

                @(posedge vif.clk);

                if (vif.rst !== 1'b0) begin
                    abort_transaction(tr);
                    return;
                end

                if (vif.rsp_valid === 1'b1)
                    stalled_cycles++;

            end

            @(negedge vif.clk);

        end

        // ----------------------------------------------------
        // Response channel
        // ----------------------------------------------------

        vif.rsp_ready = 1'b1;

        do begin
            @(posedge vif.clk);

            if (vif.rst !== 1'b0) begin
                abort_transaction(tr);
                return;
            end

        end while (vif.rsp_valid !== 1'b1);

        // Capture accepted response
        tr.rdata   = vif.rsp_rdata;
        tr.rsp_err = vif.rsp_err;

        // Restore idle bus
        @(negedge vif.clk);
        drive_idle();

    endtask

    // --------------------------------------------------------
    // Reset interruption
    // --------------------------------------------------------

    task abort_transaction(mem_bus_item tr);

        tr.reset_aborted = 1'b1;

        @(negedge vif.clk);
        drive_idle();

    endtask

endclass

