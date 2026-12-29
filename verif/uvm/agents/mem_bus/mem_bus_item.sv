class mem_bus_item extends uvm_sequence_item;

    // --------------------------------------------------------
    // Request fields
    // --------------------------------------------------------

    rand bit [31:0] addr;
    rand bit        write;
    rand bit [31:0] wdata;
    rand bit [3:0]  wstrb;

    // --------------------------------------------------------
    // Response fields
    // --------------------------------------------------------

    logic [31:0] rdata;
    logic        rsp_err;
    bit          reset_aborted;

    // --------------------------------------------------------
    // Stimulus controls
    // --------------------------------------------------------

    rand int unsigned rsp_stall_cycles;

    // --------------------------------------------------------
    // Constraints
    // --------------------------------------------------------

    constraint c_defaults {
        if (!write) {
            soft wdata == '0;
            soft wstrb == '0;
        }

        soft rsp_stall_cycles == 0;
    }

    // --------------------------------------------------------
    // Factory registration and field automation
    // --------------------------------------------------------

    `uvm_object_utils_begin(mem_bus_item)
        `uvm_field_int(addr,             UVM_DEFAULT)
        `uvm_field_int(write,            UVM_DEFAULT)
        `uvm_field_int(wdata,            UVM_DEFAULT)
        `uvm_field_int(wstrb,            UVM_DEFAULT)
        `uvm_field_int(rdata,            UVM_DEFAULT)
        `uvm_field_int(rsp_err,          UVM_DEFAULT)
        `uvm_field_int(rsp_stall_cycles, UVM_DEFAULT)
        `uvm_field_int(reset_aborted,    UVM_DEFAULT)
    `uvm_object_utils_end

    // --------------------------------------------------------
    // Constructor
    // --------------------------------------------------------

    function new(string name = "mem_bus_item");
        super.new(name);
    endfunction

endclass

