`timescale 1ns/1ps
package matrix_mem_pkg;
    import uvm_pkg::*;
    `include "uvm_macros.svh"
    `include "matrix_mem_defines.svh"

    localparam string MEM_READ = `MATRIX_MEM_READ_MODE;
    localparam string MEM_WRITE = `MATRIX_MEM_WRITE_MODE;

    typedef bit [63:0] matrix_word_t;
    typedef matrix_word_t matrix_mem_t [bit [9:0]];

    class matrix_mem_store extends uvm_object;
        `uvm_object_utils(matrix_mem_store)
        matrix_mem_t words;
        bit [1:0] written_lanes [bit [9:0]];
        function new(string name="matrix_mem_store"); super.new(name); endfunction
    endclass

    class matrix_mem_item extends uvm_sequence_item;
        rand bit [9:0] addr;
        rand bit lane;
        rand bit [31:0] data;
        string dir;
        `uvm_object_utils_begin(matrix_mem_item)
            `uvm_field_int(addr, UVM_ALL_ON)
            `uvm_field_int(lane, UVM_ALL_ON)
            `uvm_field_int(data, UVM_ALL_ON)
            `uvm_field_string(dir, UVM_ALL_ON)
        `uvm_object_utils_end
        function new(string name="matrix_mem_item"); super.new(name); endfunction
    endclass

    class matrix_mem_sequencer extends uvm_sequencer #(matrix_mem_item);
        `uvm_component_utils(matrix_mem_sequencer)
        function new(string name, uvm_component parent); super.new(name,parent); endfunction
    endclass

    class matrix_mem_ready_seq extends uvm_sequence #(matrix_mem_item);
        `uvm_object_utils(matrix_mem_ready_seq)
        string mode;
        function new(string name="matrix_mem_ready_seq"); super.new(name); endfunction
        task body();
            matrix_mem_item tr;
            forever begin
                tr = matrix_mem_item::type_id::create("tr");
                start_item(tr);
                tr.dir = mode;
                finish_item(tr);
            end
        endtask
    endclass

    class matrix_mem_driver extends uvm_driver #(matrix_mem_item);
        `uvm_component_utils(matrix_mem_driver)
        virtual matrix_mem_if vif;
        matrix_mem_store mem;
        string mode;

        function new(string name, uvm_component parent); super.new(name,parent); endfunction

        virtual function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            if (!uvm_config_db#(virtual matrix_mem_if)::get(this,"","vif",vif))
                `uvm_fatal("NO_MEM_VIF", {get_full_name()," missing matrix_mem_if"})
            if (!uvm_config_db#(string)::get(this,"","mode",mode))
                `uvm_fatal("NO_MEM_MODE", {get_full_name()," missing READ/WRITE mode"})
            if (!uvm_config_db#(matrix_mem_store)::get(this,"","mem",mem))
                `uvm_fatal("NO_MEM_MODEL", {get_full_name()," missing memory model"})
            if (mode != MEM_READ && mode != MEM_WRITE)
                `uvm_fatal("BAD_MEM_MODE", $sformatf("Unsupported mode %s",mode))
        endfunction

        task automatic service_lane(input bit lane,
                                    input bit [9:0] address,
                                    input bit [31:0] bus_data);
            matrix_mem_item tr;
            matrix_word_t word;
            seq_item_port.get_next_item(tr);
            tr.addr = address;
            tr.lane = lane;
            tr.dir = mode;
            if (mode == MEM_READ) begin
                if (mem.words.exists(address)) word = mem.words[address];
                else begin
                    `uvm_error("MEM_UNINITIALIZED", $sformatf("Read from uninitialized address 0x%03h",address))
                    word = '0;
                end
                vif.data[lane*32 +: 32] <= word[lane*32 +: 32];
                tr.data = word[lane*32 +: 32];
            end else begin
                tr.data = bus_data;
                if (!mem.words.exists(address)) mem.words[address] = '0;
                if (!mem.written_lanes.exists(address)) mem.written_lanes[address] = '0;
                mem.words[address][lane*32 +: 32] = tr.data;
                mem.written_lanes[address][lane] = 1'b1;
            end
            seq_item_port.item_done();
        endtask

        task run_phase(uvm_phase phase);
            bit [19:0] request_addr;
            bit [63:0] request_data;
            bit [1:0] request_enable;
            super.run_phase(phase);
            if (mode == MEM_READ) vif.data = '0;
            wait (vif.reset === 1'b0);
            forever begin
                @(posedge vif.clk);
                if (vif.reset) begin
                    if (mode == MEM_READ) vif.data <= '0;
                end else begin
                    // Snapshot the bus before get_next_item can yield.
                    request_addr = vif.addr;
                    request_data = vif.data;
                    request_enable = vif.enable;
                    if (request_enable[0])
                        service_lane(0,request_addr[9:0],request_data[31:0]);
                    if (request_enable[1])
                        service_lane(1,request_addr[19:10],request_data[63:32]);
                end
            end
        endtask
    endclass

    class matrix_mem_agent extends uvm_agent;
        `uvm_component_utils(matrix_mem_agent)
        matrix_mem_sequencer sqr;
        matrix_mem_driver drv;
        virtual matrix_mem_if vif;
        string mode;
        matrix_mem_store mem;

        function new(string name, uvm_component parent); super.new(name,parent); endfunction
        virtual function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            if (!uvm_config_db#(virtual matrix_mem_if)::get(this,"","vif",vif))
                `uvm_fatal("NO_MEM_VIF", {get_full_name()," missing matrix_mem_if"})
            if (!uvm_config_db#(string)::get(this,"","mode",mode))
                `uvm_fatal("NO_MEM_MODE", {get_full_name()," missing mode"})
            mem = matrix_mem_store::type_id::create("mem");
            drv = matrix_mem_driver::type_id::create("drv",this);
            sqr = matrix_mem_sequencer::type_id::create("sqr",this);
            uvm_config_db#(virtual matrix_mem_if)::set(this,"drv","vif",vif);
            uvm_config_db#(string)::set(this,"drv","mode",mode);
            uvm_config_db#(matrix_mem_store)::set(this,"drv","mem",mem);
        endfunction
        virtual function void connect_phase(uvm_phase phase);
            super.connect_phase(phase);
            drv.seq_item_port.connect(sqr.seq_item_export);
        endfunction
    endclass
endpackage
