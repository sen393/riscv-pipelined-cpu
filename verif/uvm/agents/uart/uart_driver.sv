class uart_driver extends uvm_driver #(uart_item);

    `uvm_component_utils(uart_driver)

    virtual uart_serial_if vif;

    int unsigned baud_rate;
    realtime     bit_period;

    // --------------------------------------------------------
    // Constructor
    // --------------------------------------------------------

    function new(
        string name = "uart_driver",
        uvm_component parent = null
    );
        super.new(name, parent);
    endfunction

    // --------------------------------------------------------
    // Build phase
    // --------------------------------------------------------

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);

        if (!uvm_config_db#(virtual uart_serial_if)::get(
            this, "", "vif", vif
        )) begin
            `uvm_fatal("UART_DRV", "Virtual interface not found")
        end

        if (!uvm_config_db#(int unsigned)::get(
            this, "", "baud_rate", baud_rate
        )) begin
            baud_rate = 115_200;
        end

        if (baud_rate == 0) begin
            `uvm_fatal("UART_DRV", "Baud rate cannot be zero")
        end

        bit_period = 1s / real'(baud_rate);

    endfunction

    // --------------------------------------------------------
    // Run phase
    // --------------------------------------------------------

    task run_phase(uvm_phase phase);

        uart_item tr;

        vif.rx = 1'b1;

        forever begin

            seq_item_port.get_next_item(tr);

            drive_transaction(tr);

            seq_item_port.item_done();

        end

    endtask

    // --------------------------------------------------------
    // Drive transaction with reset handling
    // --------------------------------------------------------

    task drive_transaction(uart_item tr);

        bit frame_done;

        tr.reset_aborted = 1'b0;
        frame_done       = 1'b0;

        wait (vif.rst === 1'b0);

        fork    // sandbox fork to isolate 'disable fork;'
            begin

                fork
                    begin
                        drive_frame(tr);
                        frame_done = 1'b1;
                    end

                    begin
                        wait (vif.rst !== 1'b0);
                    end
                join_any

                disable fork;

            end
        join

        if (!frame_done || vif.rst !== 1'b0)
            tr.reset_aborted = 1'b1;

        vif.rx = 1'b1;

    endtask

    // --------------------------------------------------------
    // Generate serial waveform
    // --------------------------------------------------------

    task drive_frame(uart_item tr);

        // Optional asynchronous start delay
        if (tr.start_delay_ps > 0)
            #(tr.start_delay_ps * 1ps);

        case (tr.frame_kind)

            UART_FRAME_VALID: begin
                drive_data_frame(tr.data, 1'b1);
            end

            UART_FRAME_BAD_STOP: begin
                drive_data_frame(tr.data, 1'b0);

                // Allow receiver to recover to idle
                vif.rx = 1'b1;
                #(bit_period);
            end

            UART_FRAME_FALSE_START: begin

                // Low pulse too short to be a valid start bit
                vif.rx = 1'b0;
                #(bit_period / 4.0);

                vif.rx = 1'b1;
                #(bit_period * 3.0 / 4.0);

            end

            default: begin
                `uvm_fatal("UART_DRV", "Unsupported frame kind")
            end

        endcase

        // Additional inter-frame idle time
        vif.rx = 1'b1;

        if (tr.idle_bits > 0)
            #(bit_period * tr.idle_bits);

    endtask

    // --------------------------------------------------------
    // Generate 8N1 data frame
    // --------------------------------------------------------

    task drive_data_frame(
        logic [7:0] data,
        logic       stop_bit
    );

        // Start bit
        vif.rx = 1'b0;
        #(bit_period);

        // Eight data bits, LSB first
        for (int i = 0; i < 8; i++) begin

            vif.rx = data[i];
            #(bit_period);

        end

        // Stop bit
        vif.rx = stop_bit;
        #(bit_period);

    endtask

endclass

