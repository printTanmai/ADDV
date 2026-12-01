`timescale 1ns/1ps

// Lab 6 Part 1: move only the APB control traffic into UVM. The existing
// matrix RAM loader and matrix C checker remain in tb_matmul_uvm.
package lab6_part1_pkg;
    import uvm_pkg::*;
    import apb_common_pkg::*;
    import apb_master_pkg::*;
    import lab3_apb_pkg::*;
    `include "uvm_macros.svh"

    ////////////////////////////////////////////////////////////////////
    // Sequence: configure CSRs, start the accelerator and poll for DONE.
    ////////////////////////////////////////////////////////////////////
    class matmul_apb_sequence extends uvm_sequence #(apb_master_seq_item);
        `uvm_object_utils(matmul_apb_sequence)

        // This interface coordinates the unchanged module-side RAM tasks.
        // It is NOT the APB virtual interface and never drives APB pins.
        virtual matmul_tb_control_if ctrl;

        function new(string name = "matmul_apb_sequence");
            super.new(name);
        endfunction

        // Each call produces one request for the VIP sequencer/driver.
        // The adapted driver returns read data in this SAME item before
        // item_done(), so the value is available after finish_item().
        task automatic access_csr(
            input bit is_write,
            input logic [15:0] address, write_data,
            output logic [15:0] read_data
        );
            apb_master_seq_item tr;
            tr = apb_master_seq_item::type_id::create("csr_transaction");
            start_item(tr);
            tr.addr = address;
            tr.data = write_data;
            tr.apb_tr = is_write ? apb_master_seq_item::WRITE
                                : apb_master_seq_item::READ;
            tr.delay = 0; // Directed sequence; no extra random idle cycles.
            finish_item(tr);
            read_data = tr.data;

            `uvm_info("APB_SEQUENCE", $sformatf("%s address=0x%04h data=0x%04h",
                is_write ? "WRITE" : "READ ", address, tr.data), UVM_LOW)
            `uvm_info("APB_SEQUENCE_DETAIL", tr.convert2string(), UVM_HIGH)
            if ($test$plusargs("PRINT_OBJECT"))
                tr.print();
        endtask

        task automatic write_csr(input logic [15:0] address, value);
            logic [15:0] unused;
            access_csr(1, address, value, unused);
        endtask

        task automatic read_csr(input logic [15:0] address,
                                output logic [15:0] value);
            access_csr(0, address, '0, value);
        endtask

        task automatic verify_register(input logic [15:0] address, expected);
            logic [15:0] value;
            read_csr(address, value);
            if (value !== expected)
                `uvm_fatal("CSR_MISMATCH", $sformatf(
                    "Register 0x%04h read 0x%04h; expected 0x%04h",
                    address, value, expected))
        endtask

        virtual task body();
            int polls, accepted_before;
            logic [15:0] status_value, flags_value;

            if (ctrl == null)
                `uvm_fatal("NO_TB_CTRL", "Sequence needs the matrix checker control interface")

            `uvm_info("MATRIX_SEQUENCE", $sformatf(
                "Configure and run %s: A=%0d B=%0d C=%0d strides=%0d/%0d/%0d",
                ctrl.case_name, ctrl.base_a, ctrl.base_b, ctrl.base_c,
                ctrl.sa, ctrl.sb, ctrl.sc), UVM_LOW)

            // Same addresses, strides and readback checks as the Lab 3 test.
            write_csr(REG_ADDR_A, 16'(ctrl.base_a));
            write_csr(REG_ADDR_B, 16'(ctrl.base_b));
            write_csr(REG_ADDR_C, 16'(ctrl.base_c));
            write_csr(REG_STRIDE_A, 16'(ctrl.sa));
            write_csr(REG_STRIDE_B, 16'(ctrl.sb));
            write_csr(REG_STRIDE_C, 16'(ctrl.sc));
            verify_register(REG_ADDR_A, 16'(ctrl.base_a));
            verify_register(REG_ADDR_B, 16'(ctrl.base_b));
            verify_register(REG_ADDR_C, 16'(ctrl.base_c));
            verify_register(REG_STRIDE_A, 16'(ctrl.sa));
            verify_register(REG_STRIDE_B, 16'(ctrl.sb));
            verify_register(REG_STRIDE_C, 16'(ctrl.sc));

            accepted_before = ctrl.accepted_jobs;
            write_csr(REG_CONTROL, 16'h0001);
            verify_register(REG_STATUS, 16'h0002); // BUSY=1, old DONE cleared.

            // Existing corner case: busy-time writes must not change the
            // current configuration or launch a second computation.
            if (ctrl.try_busy_writes) begin
                write_csr(REG_ADDR_A, 16'h03ff);
                write_csr(REG_STRIDE_C, 16'h00ff);
                write_csr(REG_CONTROL, 16'h0001);
                verify_register(REG_ADDR_A, 16'(ctrl.base_a));
                verify_register(REG_STRIDE_C, 16'(ctrl.sc));
            end

            polls = 0;
            status_value = 0;
            while (!status_value[0] && polls < 100) begin
                read_csr(REG_STATUS, status_value);
                polls++;
            end
            if (status_value[0] !== 1'b1 || status_value[1] !== 1'b0)
                `uvm_fatal("DONE_TIMEOUT", "DONE did not assert with BUSY clear within 100 polls")
            if (ctrl.accepted_jobs != accepted_before + 1)
                `uvm_fatal("START_COUNT", "START was lost or busy-time START retriggered the core")

            read_csr(REG_FLAGS, flags_value);
            if (flags_value !== {15'b0, ctrl.expected_exception})
                `uvm_fatal("FLAGS", $sformatf("Case %s flags=%04h expected=%0b",
                    ctrl.case_name, flags_value, ctrl.expected_exception))
            if (ctrl.saw_live_exception !== ctrl.expected_exception)
                `uvm_fatal("LIVE_EXCEPTION", $sformatf(
                    "Live exception mismatch in case %s", ctrl.case_name))
            if (ctrl.case_name == "underflow_pulse" && ctrl.core_exception !== 1'b0)
                `uvm_fatal("EXCEPTION_PULSE", "Expected live exception pulse to clear while FLAGS stays set")

            // No matrix arithmetic or RAM implementation is moved into UVM.
            // Ask the inherited checker to read all 64 C results and guard.
            ctrl.flags_value = flags_value;
            ctrl.check_case();

            repeat (4) @(negedge ctrl.PCLK);
            verify_register(REG_STATUS, 16'h0001);
            verify_register(REG_FLAGS, {15'b0, ctrl.expected_exception});
            `uvm_info("MATRIX_SEQUENCE", $sformatf(
                "PASS %s: %0d DONE polls, results and sticky status checked",
                ctrl.case_name, polls), UVM_LOW)
        endtask
    endclass

    ////////////////////////////////////////////////////////////////////
    // Environment: one active master agent. The APB slave is the DUT.
    ////////////////////////////////////////////////////////////////////
    class matmul_apb_env extends uvm_env;
        `uvm_component_utils(matmul_apb_env)

        apb_master_agent master_agent;
        apb_master_config cfg;
        virtual apb_if vif;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        virtual function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            if (!uvm_config_db#(virtual apb_if)::get(this, "", "apb_vif", vif))
                `uvm_fatal("NO_APB_IF", "Environment did not receive the APB interface")

            cfg = apb_master_config::type_id::create("cfg");
            cfg.is_active = UVM_ACTIVE;
            // The inherited C checker is retained; no VIP slave or second
            // scoreboard is needed for Part 1. Optional VIP coverage is off.
            cfg.has_coverage = 0;
            cfg.has_scoreboard = 0;
            uvm_config_db#(apb_master_config)::set(
                this, "master_agent", "apb_master_config", cfg);
            uvm_config_db#(virtual apb_if)::set(
                this, "master_agent*", "apb_vif", vif);
            master_agent = apb_master_agent::type_id::create("master_agent", this);
        endfunction
    endclass

    ////////////////////////////////////////////////////////////////////
    // Test: select the existing cases and start one APB sequence per run.
    ////////////////////////////////////////////////////////////////////
    class matmul_apb_test extends uvm_test;
        `uvm_component_utils(matmul_apb_test)

        matmul_apb_env env;
        virtual apb_if vif;
        virtual matmul_tb_control_if ctrl;
        string selected_case;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        virtual function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            if (!uvm_config_db#(virtual apb_if)::get(this, "", "apb_vif", vif))
                `uvm_fatal("NO_APB_IF", "Test did not receive the APB interface")
            if (!uvm_config_db#(virtual matmul_tb_control_if)::get(
                this, "", "tb_ctrl", ctrl))
                `uvm_fatal("NO_TB_CTRL", "Test did not receive the matrix checker control interface")
            uvm_config_db#(virtual apb_if)::set(this, "env", "apb_vif", vif);
            env = matmul_apb_env::type_id::create("env", this);
        endfunction

        // Each requested debug feature can be demonstrated independently.
        virtual function void end_of_elaboration_phase(uvm_phase phase);
            uvm_resource_pool resource_pool;
            super.end_of_elaboration_phase(phase);
            if ($test$plusargs("PRINT_TOPOLOGY"))
                uvm_top.print_topology();
            if ($test$plusargs("PRINT_COMPONENT"))
                env.print();
            if ($test$plusargs("PRINT_RESOURCE_POOL")) begin
                resource_pool = uvm_resource_pool::get();
                resource_pool.dump();
            end
        endfunction

        task automatic run_case(
            input string name,
            input bit expected_exception,
            input int base_a, base_b, base_c, sa, sb, sc,
            input bit try_busy_writes
        );
            matmul_apb_sequence seq;
            ctrl.load_case(name, expected_exception, base_a, base_b, base_c,
                           sa, sb, sc, try_busy_writes);
            seq = matmul_apb_sequence::type_id::create("matmul_sequence");
            seq.ctrl = ctrl;
            seq.start(env.master_agent.m_sequencer);
        endtask

        virtual task run_phase(uvm_phase phase);
            // Raise immediately at time zero. Reset release is waited for
            // AFTER this objection so UVM cannot end the test during reset.
            phase.raise_objection(this, "Run the APB and matrix checks");
            wait (ctrl.PRESETn === 1'b1);
            if (!$value$plusargs("case=%s", selected_case)) selected_case = "all";

            if (selected_case == "normal") begin
                run_case("all_ones", 0, 16, 80, 160, 2, 3, 4, 0);
            end else if (selected_case == "exception") begin
                run_case("invalid_inf_zero", 1, 16, 128, 640, 2, 3, 4, 0);
            end else if (selected_case == "underflow") begin
                run_case("underflow_pulse", 1, 4, 80, 800, 1, 3, 2, 0);
            end else if (selected_case == "all") begin
                run_case("all_ones", 0, 16, 80, 160, 2, 3, 4, 1);
                run_case("identity_varied", 0, 32, 96, 224, 3, 2, 5, 0);
                run_case("cross_tile_permutation", 0, 6, 60, 400, 1, 5, 2, 0);
                run_case("dense_signed", 1, 48, 192, 512, 2, 1, 3, 0);
                run_case("invalid_inf_zero", 1, 16, 128, 640, 2, 3, 4, 0);
                run_case("finite_overflow", 1, 64, 256, 720, 3, 2, 5, 0);
                run_case("underflow_pulse", 1, 4, 80, 800, 1, 3, 2, 0);
                // Check exception clearing without applying global reset.
                run_case("all_ones", 0, 24, 104, 896, 2, 4, 3, 0);
            end else begin
                `uvm_fatal("BAD_CASE", $sformatf("Unknown +case=%s", selected_case))
            end

            if (ctrl.completed_jobs != ctrl.run_count ||
                ctrl.accepted_jobs != ctrl.run_count ||
                ctrl.checked_elements != 64 * ctrl.run_count)
                `uvm_fatal("END_COUNTS", "Accepted/completed jobs or checked matrix element count mismatch")
            `uvm_info("TEST_DONE", $sformatf(
                "PASS: Part 1 end-to-end, %0d runs, %0d checked matrix elements",
                ctrl.run_count, ctrl.checked_elements), UVM_LOW)
            `uvm_info("ZERO_SIGNS", $sformatf(
                "Signed-zero equivalences explicitly accepted: %0d",
                ctrl.zero_sign_equivalences), UVM_LOW)
            #20;
            phase.drop_objection(this, "All APB and matrix checks completed");
        endtask
    endclass
endpackage
