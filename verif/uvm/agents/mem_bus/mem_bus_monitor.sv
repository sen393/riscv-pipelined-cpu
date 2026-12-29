class mem_bus_monitor extends uvm_monitor;

    `uvm_component_utils(mem_bus_monitor)

    virtual mem_bus_if vif;

    uvm_analysis_port #(mem_bus_item) req_ap;
    uvm_analysis_port #(mem_bus_item) completed_ap;

    // --------------------------------------------------------
    // Constructor
    // --------------------------------------------------------

    function new(
        string name = "mem_bus_monitor",
        uvm_component parent = null
    );
        super.new(name, parent);

        req_ap       = new("req_ap", this);
        completed_ap = new("completed_ap", this);
    endfunction

    // --------------------------------------------------------
    // Build phase
    // --------------------------------------------------------

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);

        if (!uvm_config_db#(virtual mem_bus_if)::get(
            this, "", "vif", vif
        )) begin
            `uvm_fatal("MEM_BUS_MON", "Virtual interface not found")
        end
    endfunction

    // --------------------------------------------------------
    // Run phase
    // --------------------------------------------------------

    task run_phase(uvm_phase phase);

        mem_bus_item pending;
        mem_bus_item req_snapshot;

        pending = null;

        forever begin

            @(posedge vif.clk);

            // ------------------------------------------------
            // Reset handling
            // ------------------------------------------------

            if (vif.rst !== 1'b0) begin

                if (pending != null) begin

                    pending.reset_aborted = 1'b1;

                    completed_ap.write(pending);
                    pending = null;

                end

                continue;

            end

            // ------------------------------------------------
            // Request handshake
            // ------------------------------------------------

            if (vif.req_valid && vif.req_ready) begin

                if (pending != null) begin

                    `uvm_error("MEM_BUS_MON",
                        "Request accepted while another is pending")

                end else begin

                    pending = mem_bus_item::type_id::create("pending");

                    pending.addr  = vif.req_addr;
                    pending.write = vif.req_write;
                    pending.wdata = vif.req_wdata;
                    pending.wstrb = vif.req_wstrb;

                    pending.rsp_stall_cycles = 0;
                    pending.reset_aborted    = 1'b0;

                    // Publish an independent request snapshot
                    req_snapshot =
                        mem_bus_item::type_id::create("req_snapshot");

                    req_snapshot.copy(pending);

                    req_ap.write(req_snapshot);

                end

            end

            // ------------------------------------------------
            // Response backpressure
            // ------------------------------------------------

            if (pending != null &&
                vif.rsp_valid &&
                !vif.rsp_ready) begin

                pending.rsp_stall_cycles++;

            end

            // ------------------------------------------------
            // Response handshake
            // ------------------------------------------------

            if (vif.rsp_valid && vif.rsp_ready) begin

                if (pending == null) begin

                    `uvm_error("MEM_BUS_MON",
                        "Response received without a pending request")

                end else begin

                    pending.rdata   = vif.rsp_rdata;
                    pending.rsp_err = vif.rsp_err;

                    completed_ap.write(pending);

                    pending = null;

                end

            end

        end

    endtask

endclass

