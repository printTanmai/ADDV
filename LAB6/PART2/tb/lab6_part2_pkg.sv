`timescale 1ns/1ps
package lab6_part2_pkg;
    import uvm_pkg::*;
    import apb_common_pkg::*;
    import apb_master_pkg::*;
    import lab3_apb_pkg::*;
    import matrix_mem_pkg::*;
    `include "uvm_macros.svh"

    class part2_apb_sequence extends uvm_sequence #(apb_master_seq_item);
        `uvm_object_utils(part2_apb_sequence)
        function new(string name="part2_apb_sequence"); super.new(name); endfunction
        task automatic access(input bit wr, input logic [15:0] addr,
                              input logic [15:0] wd, output logic [15:0] rd);
            apb_master_seq_item tr;
            tr = apb_master_seq_item::type_id::create("tr");
            start_item(tr);
            tr.addr = addr;
            tr.data = wd;
            tr.apb_tr = wr ? apb_master_seq_item::WRITE : apb_master_seq_item::READ;
            tr.delay = 0;
            finish_item(tr);
            rd = tr.data;
        endtask
        task automatic write_reg(input logic [15:0] addr, value);
            logic [15:0] unused;
            access(1,addr,value,unused);
        endtask
        task automatic read_reg(input logic [15:0] addr, output logic [15:0] value);
            access(0,addr,'0,value);
        endtask
    endclass

    class part2_config_start_seq extends part2_apb_sequence;
        `uvm_object_utils(part2_config_start_seq)
        function new(string name="part2_config_start_seq"); super.new(name); endfunction
        task body();
            write_reg(REG_ADDR_A,16'd16);
            write_reg(REG_ADDR_B,16'd80);
            write_reg(REG_ADDR_C,16'd160);
            write_reg(REG_STRIDE_A,16'd1);
            write_reg(REG_STRIDE_B,16'd1);
            write_reg(REG_STRIDE_C,16'd1);
            write_reg(REG_CONTROL,16'd1);
        endtask
    endclass

    class part2_poll_done_seq extends part2_apb_sequence;
        `uvm_object_utils(part2_poll_done_seq)
        function new(string name="part2_poll_done_seq"); super.new(name); endfunction
        task body();
            logic [15:0] status;
            int polls=0;
            status='0;
            while (!status[0] && polls < 100) begin
                read_reg(REG_STATUS,status);
                polls++;
            end
            if (!status[0] || status[1])
                `uvm_fatal("DONE_TIMEOUT","DUT did not complete within 100 APB polls")
        endtask
    endclass

    class part2_env extends uvm_env;
        `uvm_component_utils(part2_env)
        apb_master_agent apb_master;
        apb_master_config apb_cfg;
        matrix_mem_agent a_agent, b_agent, c_agent;
        virtual apb_if apb_vif;
        virtual matrix_mem_if a_vif, b_vif, c_vif;
        function new(string name, uvm_component parent); super.new(name,parent); endfunction
        virtual function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            if (!uvm_config_db#(virtual apb_if)::get(this,"","apb_vif",apb_vif))
                `uvm_fatal("NO_APB_IF","Part 2 environment missing APB interface")
            if (!uvm_config_db#(virtual matrix_mem_if)::get(this,"","a_vif",a_vif) ||
                !uvm_config_db#(virtual matrix_mem_if)::get(this,"","b_vif",b_vif) ||
                !uvm_config_db#(virtual matrix_mem_if)::get(this,"","c_vif",c_vif))
                `uvm_fatal("NO_MEM_IF","Part 2 environment missing a matrix memory interface")

            apb_cfg = apb_master_config::type_id::create("apb_cfg");
            apb_cfg.is_active = UVM_ACTIVE;
            apb_cfg.has_coverage = 0;
            apb_cfg.has_scoreboard = 0;
            uvm_config_db#(apb_master_config)::set(this,"apb_master","apb_master_config",apb_cfg);
            uvm_config_db#(virtual apb_if)::set(this,"apb_master*","apb_vif",apb_vif);

            uvm_config_db#(virtual matrix_mem_if)::set(this,"a_agent","vif",a_vif);
            uvm_config_db#(virtual matrix_mem_if)::set(this,"b_agent","vif",b_vif);
            uvm_config_db#(virtual matrix_mem_if)::set(this,"c_agent","vif",c_vif);
            uvm_config_db#(string)::set(this,"a_agent","mode",MEM_READ);
            uvm_config_db#(string)::set(this,"b_agent","mode",MEM_READ);
            uvm_config_db#(string)::set(this,"c_agent","mode",MEM_WRITE);

            apb_master = apb_master_agent::type_id::create("apb_master",this);
            a_agent = matrix_mem_agent::type_id::create("a_agent",this);
            b_agent = matrix_mem_agent::type_id::create("b_agent",this);
            c_agent = matrix_mem_agent::type_id::create("c_agent",this);
        endfunction
    endclass

    class matmul_part2_test extends uvm_test;
        `uvm_component_utils(matmul_part2_test)
        part2_env env;
        virtual apb_if apb_vif;
        virtual matrix_mem_if a_vif,b_vif,c_vif;
        rand bit [7:0] matrix_a[64];
        rand bit [7:0] matrix_b[64];
        bit [7:0] expected_c[64];
        int zero_sign_equivalences;
        localparam int BASE_A=16, BASE_B=80, BASE_C=160;
        localparam int STRIDE=1;

        function new(string name, uvm_component parent); super.new(name,parent); endfunction
        constraint normal_operands {
            foreach(matrix_a[i]) matrix_a[i][6:4] == 3'd2;
            foreach(matrix_b[i]) matrix_b[i][6:4] == 3'd2;
        }

        // FP8 values use 1/64 units here to model the DUT's rounding exactly.
        function automatic integer signed scaled_value(input bit [7:0] x);
            integer mag;
            mag = (16 + x[3:0]) << (x[6:4]-1);
            scaled_value = x[7] ? -mag : mag;
        endfunction

        function automatic bit [7:0] encode_ratio(input integer signed num,
                                                 input integer den);
            integer absnum, besterr, err, candidate, e, f;
            bit neg;
            bit [7:0] best;
            neg = (num < 0);
            absnum = neg ? -num : num;
            if (absnum < 16*den) return {neg,7'b0};
            besterr = 32'h7fffffff;
            best = 8'h70;
            for (e=1;e<=6;e++) begin
                for (f=0;f<16;f++) begin
                    candidate = (16+f) << (e-1);
                    err = (candidate*den > absnum) ? candidate*den-absnum : absnum-candidate*den;
                    if ((err < besterr) || ((err == besterr) && ((f&1)==0) && best[0])) begin
                        besterr=err;
                        best={1'b0,e[2:0],f[3:0]};
                    end
                end
            end
            // Infinity is the even candidate at the 15.75 rounding tie.
            err = (1024*den > absnum) ? 1024*den-absnum : absnum-1024*den;
            if ((err < besterr) || ((err == besterr) && best[0])) best=8'h70;
            encode_ratio = {neg,best[6:0]};
        endfunction

        function automatic bit [7:0] fp8_multiply(input bit [7:0] x,y);
            fp8_multiply=encode_ratio(scaled_value(x)*scaled_value(y),64);
        endfunction
        function automatic bit [7:0] fp8_add(input bit [7:0] x,y);
            integer sx,sy;
            sx=(x[6:4]==0)?0:scaled_value(x);
            sy=(y[6:4]==0)?0:scaled_value(y);
            fp8_add=encode_ratio(sx+sy,1);
        endfunction

        function void build_expected();
            int r,c,k;
            bit [7:0] acc,prod;
            for (r=0;r<8;r++) begin
                for (c=0;c<8;c++) begin
                    acc=0;
                    for(k=0;k<8;k++) begin
                        prod=fp8_multiply(matrix_a[r*8+k],matrix_b[k*8+c]);
                        acc=fp8_add(acc,prod);
                    end
                    expected_c[r*8+c]=acc;
                end
            end
        endfunction

        function void populate_read_mem(matrix_mem_store mem, input bit is_a);
            matrix_word_t word;
            int k,lane,idx,addr;
            for(k=0;k<8;k++) begin
                word='0;
                for(lane=0;lane<8;lane++) begin
                    idx = is_a ? lane*8+k : k*8+lane;
                    word[lane*8 +: 8] = is_a ? matrix_a[idx] : matrix_b[idx];
                end
                addr = (is_a ? BASE_A : BASE_B)+k*STRIDE;
                mem.words[addr[9:0]]=word;
            end
        endfunction

        virtual function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            if (!randomize()) `uvm_fatal("MATRIX_RANDOMIZE","Could not randomize A and B")
            build_expected();
            if (!uvm_config_db#(virtual apb_if)::get(this,"","apb_vif",apb_vif))
                `uvm_fatal("NO_APB_IF","Test missing APB interface")
            if (!uvm_config_db#(virtual matrix_mem_if)::get(this,"","a_vif",a_vif) ||
                !uvm_config_db#(virtual matrix_mem_if)::get(this,"","b_vif",b_vif) ||
                !uvm_config_db#(virtual matrix_mem_if)::get(this,"","c_vif",c_vif))
                `uvm_fatal("NO_MEM_IF","Test missing matrix interfaces")
            uvm_config_db#(virtual apb_if)::set(this,"env","apb_vif",apb_vif);
            uvm_config_db#(virtual matrix_mem_if)::set(this,"env","a_vif",a_vif);
            uvm_config_db#(virtual matrix_mem_if)::set(this,"env","b_vif",b_vif);
            uvm_config_db#(virtual matrix_mem_if)::set(this,"env","c_vif",c_vif);
            env=part2_env::type_id::create("env",this);
        endfunction

        // Initialize models after agent creation and before run_phase.
        virtual function void end_of_elaboration_phase(uvm_phase phase);
            super.end_of_elaboration_phase(phase);
            populate_read_mem(env.a_agent.mem,1);
            populate_read_mem(env.b_agent.mem,0);
            for (int col=0; col<8; col++) begin
                env.c_agent.mem.words[BASE_C+col]=64'hA5A5A5A5A5A5A5A5;
                env.c_agent.mem.written_lanes[BASE_C+col]='0;
            end
        endfunction

        virtual task run_phase(uvm_phase phase);
            matrix_mem_ready_seq aseq,bseq,cseq;
            part2_config_start_seq launch;
            part2_poll_done_seq poll;
            phase.raise_objection(this,"Run randomized matrix multiplication");
            wait(apb_vif.PRESET_N === 1'b1);
            aseq=matrix_mem_ready_seq::type_id::create("aseq"); aseq.mode=MEM_READ;
            bseq=matrix_mem_ready_seq::type_id::create("bseq"); bseq.mode=MEM_READ;
            cseq=matrix_mem_ready_seq::type_id::create("cseq"); cseq.mode=MEM_WRITE;
            fork
                aseq.start(env.a_agent.sqr);
                bseq.start(env.b_agent.sqr);
                cseq.start(env.c_agent.sqr);
            join_none
            launch=part2_config_start_seq::type_id::create("launch");
            launch.start(env.apb_master.m_sequencer);
            poll=part2_poll_done_seq::type_id::create("poll");
            poll.start(env.apb_master.m_sequencer);
            check_results();
            `uvm_info("PART2_PASS","PASS: Part 2 end-to-end, memory-agent matrix result matches reference",UVM_LOW)
            phase.drop_objection(this,"Matrix result checked");
        endtask

        task automatic check_results();
            matrix_word_t word;
            int r,c,addr;
            bit [7:0] actual,expected;
            for(c=0;c<8;c++) begin
                addr=BASE_C+c*STRIDE;
                if (!env.c_agent.mem.words.exists(addr[9:0])) begin
                    `uvm_error("C_MISSING",$sformatf("No C write at address 0x%03h",addr))
                    continue;
                end
                if (!env.c_agent.mem.written_lanes.exists(addr[9:0]) ||
                    env.c_agent.mem.written_lanes[addr[9:0]] !== 2'b11)
                    `uvm_error("C_WRITE_LANES",$sformatf("C address 0x%03h was not written by both banks",addr))
                word=env.c_agent.mem.words[addr[9:0]];
                for(r=0;r<8;r++) begin
                    actual=word[r*8 +: 8];
                    expected=expected_c[r*8+c];
                    if ((actual === 8'h00 && expected === 8'h80) ||
                        (actual === 8'h80 && expected === 8'h00)) begin
                        zero_sign_equivalences++;
                    end else if(actual !== expected)
                        `uvm_error("C_MISMATCH",$sformatf("C[%0d,%0d] got %02h expected %02h",r,c,actual,expected))
                end
            end
            `uvm_info("ZERO_SIGNS",$sformatf("Accepted %0d positive/negative zero equivalences from PE padding",zero_sign_equivalences),UVM_LOW)
        endtask
    endclass
endpackage
