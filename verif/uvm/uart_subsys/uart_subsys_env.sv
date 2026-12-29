class uart_subsys_env extends uvm_env;

    `uvm_component_utils(uart_subsys_env)

    // --------------------------------------------------------
    // Environment components
    // --------------------------------------------------------

    mem_bus_agent          bus_agent;
    uart_agent             serial_agent;
    uart_subsys_scoreboard scoreboard;
    uart_subsys_coverage   cov;

    // --------------------------------------------------------
    // Constructor
    // --------------------------------------------------------

    function new(
        string name = "uart_subsys_env",
        uvm_component parent = null
    );
        super.new(name, parent);
    endfunction

    // --------------------------------------------------------
    // Build phase
    // --------------------------------------------------------

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);

        bus_agent = mem_bus_agent::type_id::create(
            "bus_agent", this
        );

        serial_agent = uart_agent::type_id::create(
            "serial_agent", this
        );

        scoreboard = uart_subsys_scoreboard::type_id::create(
            "scoreboard", this
        );

        cov = uart_subsys_coverage::type_id::create("cov", this);

    endfunction

    // --------------------------------------------------------
    // Connect phase
    // --------------------------------------------------------

    function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);

        // Memory bus analysis connections
        bus_agent.req_ap.connect(
            scoreboard.bus_req_imp
        );

        bus_agent.completed_ap.connect(
            scoreboard.bus_completed_imp
        );

        // UART analysis connections
        serial_agent.rx_ap.connect(
            scoreboard.uart_rx_imp
        );

        serial_agent.tx_ap.connect(
            scoreboard.uart_tx_imp
        );

        // Functional coverage connections
        bus_agent.completed_ap.connect(cov.bus_imp);

        serial_agent.rx_ap.connect(cov.rx_imp);
        serial_agent.tx_ap.connect(cov.tx_imp);

    endfunction

endclass

