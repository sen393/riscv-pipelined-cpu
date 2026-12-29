class mem_bus_sequencer extends uvm_sequencer #(mem_bus_item);

    `uvm_component_utils(mem_bus_sequencer)

    function new(
        string name = "mem_bus_sequencer",
        uvm_component parent = null
    );
        super.new(name, parent);
    endfunction

endclass

