class mem_bus_access_seq extends uvm_sequence #(mem_bus_item);

    `uvm_object_utils(mem_bus_access_seq)

    mem_bus_item tr;

    function new(string name = "mem_bus_access_seq");
        super.new(name);

        tr = mem_bus_item::type_id::create("tr");
    endfunction

    task body();

        start_item(tr);
        finish_item(tr);

    endtask

endclass


class uart_frame_seq extends uvm_sequence #(uart_item);

    `uvm_object_utils(uart_frame_seq)

    uart_item tr;

    function new(string name = "uart_frame_seq");
        super.new(name);

        tr = uart_item::type_id::create("tr");
    endfunction

    task body();

        start_item(tr);
        finish_item(tr);

    endtask

endclass

