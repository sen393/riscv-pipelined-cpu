class mem_bus_agent extends uvm_agent;

    `uvm_component_utils(mem_bus_agent)

    // --------------------------------------------------------
    // Agent components
    // --------------------------------------------------------

    mem_bus_sequencer seqr;
    mem_bus_driver    drv;
    mem_bus_monitor   mon;

    virtual mem_bus_if vif;

    uvm_analysis_port #(mem_bus_item) req_ap;
    uvm_analysis_port #(mem_bus_item) completed_ap;

    // --------------------------------------------------------
    // Constructor
    // --------------------------------------------------------

    function new(
        string name = "mem_bus_agent",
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

        // Retrieve virtual interface
        if (!uvm_config_db#(virtual mem_bus_if)::get(
            this, "", "vif", vif
        )) begin
            `uvm_fatal("MEM_BUS_AGENT", "Virtual interface not found")
        end

        // Monitor is always present
        mon = mem_bus_monitor::type_id::create("mon", this);

        uvm_config_db#(virtual mem_bus_if)::set(
            this, "mon", "vif", vif
        );

        // Driver and sequencer only exist in active mode
        if (get_is_active() == UVM_ACTIVE) begin

            seqr = mem_bus_sequencer::type_id::create("seqr", this);
            drv  = mem_bus_driver::type_id::create("drv", this);

            uvm_config_db#(virtual mem_bus_if)::set(
                this, "drv", "vif", vif
            );

        end

    endfunction

    // --------------------------------------------------------
    // Connect phase
    // --------------------------------------------------------

    function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);

        if (get_is_active() == UVM_ACTIVE) begin

            drv.seq_item_port.connect(seqr.seq_item_export);

        end

        // Expose monitor analysis ports through the agent
        mon.req_ap.connect(req_ap);
        mon.completed_ap.connect(completed_ap);

    endfunction

endclass

