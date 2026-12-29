class uart_monitor extends uvm_monitor;

    `uvm_component_utils(uart_monitor)

    virtual uart_serial_if vif;

    int unsigned baud_rate;
    realtime     bit_period;

    uvm_analysis_port #(uart_item) rx_ap;
    uvm_analysis_port #(uart_item) tx_ap;

    // --------------------------------------------------------
    // Constructor
    // --------------------------------------------------------

    function new(
        string name = "uart_monitor",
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

        if (!uvm_config_db#(virtual uart_serial_if)::get(
            this, "", "vif", vif
        )) begin
            `uvm_fatal("UART_MON", "Virtual interface not found")
        end

        if (!uvm_config_db#(int unsigned)::get(
            this, "", "baud_rate", baud_rate
        )) begin
            baud_rate = 115_200;
        end

        if (baud_rate == 0) begin
            `uvm_fatal("UART_MON", "Baud rate cannot be zero")
        end

        bit_period = 1s / real'(baud_rate);

    endfunction

    // --------------------------------------------------------
    // Run phase
    // --------------------------------------------------------

    task run_phase(uvm_phase phase);

        fork
            monitor_channel(1'b0); // RX
            monitor_channel(1'b1); // TX
        join

    endtask

    // --------------------------------------------------------
    // Monitor channel with reset handling
    // --------------------------------------------------------

    task monitor_channel(bit observe_tx);

        forever begin

            wait (vif.rst === 1'b0);

            fork    // sandbox to contain 'disable fork;'
                begin

                    fork
                        begin
                            forever begin
                                decode_frame(observe_tx);
                            end
                        end

                        begin
                            wait (vif.rst !== 1'b0);
                        end
                    join_any

                    disable fork;

                end
            join

        end

    endtask

    // --------------------------------------------------------
    // Wait for potential start bit
    // --------------------------------------------------------

    task wait_for_start(bit observe_tx);

        if (observe_tx) begin

            wait (vif.tx === 1'b1);
            @(negedge vif.tx);

        end else begin

            wait (vif.rx === 1'b1);
            @(negedge vif.rx);

        end

    endtask

    // --------------------------------------------------------
    // Sample selected serial channel
    // --------------------------------------------------------

    function logic sample_line(bit observe_tx);

        return observe_tx ? vif.tx : vif.rx;

    endfunction

    // --------------------------------------------------------
    // Decode UART frame
    // --------------------------------------------------------

    task decode_frame(bit observe_tx);

        uart_item tr;
        logic sampled_bit;

        wait_for_start(observe_tx);

        tr = uart_item::type_id::create("tr");

        tr.data          = '0;
        tr.reset_aborted = 1'b0;

        // ----------------------------------------------------
        // Start bit
        // ----------------------------------------------------

        #(bit_period / 2.0);

        sampled_bit = sample_line(observe_tx);

        if (sampled_bit === 1'b1) begin

            tr.frame_kind = UART_FRAME_FALSE_START;

            publish_frame(tr, observe_tx);
            return;

        end else if (sampled_bit !== 1'b0) begin

            `uvm_error("UART_MON", "Unknown start-bit value")
            return;

        end

        // ----------------------------------------------------
        // Data bits
        // ----------------------------------------------------

        for (int i = 0; i < 8; i++) begin

            #(bit_period);

            tr.data[i] = sample_line(observe_tx);

            if ($isunknown(tr.data[i])) begin
                `uvm_error("UART_MON", "Unknown data-bit value")
            end

        end

        // ----------------------------------------------------
        // Stop bit
        // ----------------------------------------------------

        #(bit_period);

        sampled_bit = sample_line(observe_tx);

        case (sampled_bit)

            1'b1:
                tr.frame_kind = UART_FRAME_VALID;

            1'b0:
                tr.frame_kind = UART_FRAME_BAD_STOP;

            default: begin
                `uvm_error("UART_MON", "Unknown stop-bit value")
                return;
            end

        endcase

        // ----------------------------------------------------
        // Publish decoded frame
        // ----------------------------------------------------

        publish_frame(tr, observe_tx);

    endtask

    // --------------------------------------------------------
    // Publish through selected analysis port
    // --------------------------------------------------------

    function void publish_frame(
        uart_item tr,
        bit observe_tx
    );

        if (vif.rst !== 1'b0)
            return;

        if (observe_tx)
            tx_ap.write(tr);
        else
            rx_ap.write(tr);

    endfunction

endclass

