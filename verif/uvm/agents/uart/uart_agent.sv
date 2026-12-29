class uart_agent extends uvm_agent;

    `uvm_component_utils(uart_agent)

    // --------------------------------------------------------
    // Agent components
    // --------------------------------------------------------

    uart_sequencer seqr;
    uart_driver    drv;
    uart_monitor   mon;

    virtual uart_serial_if vif;

    int unsigned baud_rate;

    uvm_analysis_port #(uart_item) rx_ap;
    uvm_analysis_port #(uart_item) tx_ap;

    // --------------------------------------------------------
    // Constructor
    // --------------------------------------------------------

    function new(
        string name = "uart_agent",
        uvm_component parent = null
    );
        super.new(name, parent);

        rx_ap = new("rx_ap", this);
        tx_ap = new("tx_ap", this);
    endfunction

    // --------------------------------------------------------
    // Build phase
    // --------------------------------------------------------

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);

        // Retrieve virtual interface
        if (!uvm_config_db#(virtual uart_serial_if)::get(
            this, "", "vif", vif
        )) begin
            `uvm_fatal("UART_AGENT", "Virtual interface not found")
        end

        // Retrieve baud rate
        if (!uvm_config_db#(int unsigned)::get(
            this, "", "baud_rate", baud_rate
        )) begin
            baud_rate = 115_200;
        end

        if (baud_rate == 0) begin
            `uvm_fatal("UART_AGENT", "Baud rate cannot be zero")
        end

        // Monitor is always present
        mon = uart_monitor::type_id::create("mon", this);

        uvm_config_db#(virtual uart_serial_if)::set(
            this, "mon", "vif", vif
        );

        uvm_config_db#(int unsigned)::set(
            this, "mon", "baud_rate", baud_rate
        );

        // Driver and sequencer only exist in active mode
        if (get_is_active() == UVM_ACTIVE) begin

            seqr = uart_sequencer::type_id::create("seqr", this);
            drv  = uart_driver::type_id::create("drv", this);

            uvm_config_db#(virtual uart_serial_if)::set(
                this, "drv", "vif", vif
            );

            uvm_config_db#(int unsigned)::set(
                this, "drv", "baud_rate", baud_rate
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

        // Expose monitor analysis ports
        mon.rx_ap.connect(rx_ap);
        mon.tx_ap.connect(tx_ap);

    endfunction

endclass

