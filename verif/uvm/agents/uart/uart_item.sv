typedef enum {
    UART_FRAME_VALID,
    UART_FRAME_BAD_STOP,
    UART_FRAME_FALSE_START
} uart_frame_kind_e;


class uart_item extends uvm_sequence_item;

    // --------------------------------------------------------
    // Frame fields
    // --------------------------------------------------------

    rand logic [7:0]     data;
    rand uart_frame_kind_e frame_kind;

    // --------------------------------------------------------
    // Timing controls
    // --------------------------------------------------------

    rand int unsigned start_delay_ps;
    rand int unsigned idle_bits;

    // --------------------------------------------------------
    // Transaction status
    // --------------------------------------------------------

    bit reset_aborted;

    // --------------------------------------------------------
    // Constraints
    // --------------------------------------------------------

    constraint c_defaults {
        soft frame_kind     == UART_FRAME_VALID;
        soft start_delay_ps == 0;
        soft idle_bits      == 0;
    }

    // --------------------------------------------------------
    // Factory registration
    // --------------------------------------------------------

    `uvm_object_utils_begin(uart_item)
        `uvm_field_int(data, UVM_DEFAULT)
        `uvm_field_enum(uart_frame_kind_e, frame_kind, UVM_DEFAULT)
        `uvm_field_int(start_delay_ps, UVM_DEFAULT)
        `uvm_field_int(idle_bits, UVM_DEFAULT)
        `uvm_field_int(reset_aborted, UVM_DEFAULT)
    `uvm_object_utils_end

    // --------------------------------------------------------
    // Constructor
    // --------------------------------------------------------

    function new(string name = "uart_item");
        super.new(name);
    endfunction

endclass

