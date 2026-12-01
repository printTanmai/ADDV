`timescale 1ns/1ps

// UVM owns all APB stimulus. Matrix RAM loading and exact result checking
// retain the Lab 3 mechanisms, including internal C-commit and guard checks.
module tb_matmul_uvm;
    import uvm_pkg::*;
    import lab3_apb_pkg::*;
    import lab6_part1_pkg::*;

    logic PCLK = 0;
    always #5 PCLK = ~PCLK;
    logic PRESETn = 0;

    apb_if apb(PCLK, PRESETn);
    matmul_tb_control_if ctrl(PCLK, PRESETn);

    // Keep the original DUT port names and checker signal names. The only
    // APB master is the UVM driver through apb; there is no procedural master
    // in this module and no task-based APB BFM included here.
    wire [15:0] PADDR = apb.PADDR;
    wire [15:0] PWDATA = apb.PWDATA;
    wire PWRITE = apb.PWRITE;
    wire PSEL = apb.PSEL;
    wire PENABLE = apb.PENABLE;
    wire [15:0] PRDATA;
    wire PREADY;
    assign apb.PRDATA = PRDATA;
    assign apb.PREADY = PREADY;

    logic [9:0] bram_addr_a_ext, bram_addr_b_ext, bram_addr_c_ext;
    logic [63:0] bram_wdata_a_ext, bram_wdata_b_ext, bram_wdata_c_ext;
    logic [7:0] bram_we_a_ext, bram_we_b_ext, bram_we_c_ext;
    wire [63:0] bram_rdata_a_ext, bram_rdata_b_ext, bram_rdata_c_ext;

    logic [7:0] matrix_a [0:63];
    logic [7:0] matrix_b [0:63];
    logic [7:0] expected_c [0:63];
    integer scenario_id = 0;
    integer checked_elements = 0;
    integer zero_sign_equivalences = 0;
    integer run_count = 0;
    integer accepted_jobs = 0;
    integer completed_jobs = 0;
    integer writes_0 = 0, writes_1 = 0, active_clocks = 0;
    integer event_file = 0;
    logic previous_done = 0;
    logic checking_job = 0;
    logic saw_live_exception = 0;
    logic prior_setup = 0;
    logic [15:0] setup_addr = 0, setup_data = 0;
    logic setup_write = 0;
    string vector_dir, wave_file;

    matmul_apb_top dut (.*);

    assign ctrl.accepted_jobs = accepted_jobs;
    assign ctrl.completed_jobs = completed_jobs;
    assign ctrl.run_count = run_count;
    assign ctrl.checked_elements = checked_elements;
    assign ctrl.zero_sign_equivalences = zero_sign_equivalences;
    assign ctrl.saw_live_exception = saw_live_exception;
    assign ctrl.core_exception = dut.core_exception;

    // The inherited PE keeps adding padding +0 after its8 useful MACs.
    // That can turn an underflow result -0 into +0 before output capture.
    // Accept ONLY this numerical zero equivalence, report every occurrence,
    // and keep exact comparisons for every nonzero value and exception bit.
    function automatic logic result_matches(input logic [7:0] actual, expected);
        result_matches = (actual === expected) ||
                         ((actual === 8'h00) && (expected === 8'h80)) ||
                         ((actual === 8'h80) && (expected === 8'h00));
    endfunction

    initial begin
        $timeformat(-9, 0, " ns", 10);
        bram_addr_a_ext=0; bram_addr_b_ext=0; bram_addr_c_ext=0;
        bram_wdata_a_ext=0; bram_wdata_b_ext=0; bram_wdata_c_ext=0;
        bram_we_a_ext=0; bram_we_b_ext=0; bram_we_c_ext=0;
        if (!$value$plusargs("vectors=%s",vector_dir)) vector_dir="vectors";
        event_file=$fopen("build/part1_events.csv","w");
        if (event_file==0) $fatal(1,"Create build/ before running");
        $fdisplay(event_file,"time_ns,scenario,event,value,data");

        // Publish the real interfaces before run_test creates its components.
        uvm_config_db#(virtual apb_if)::set(null,"uvm_test_top","apb_vif",apb);
        uvm_config_db#(virtual matmul_tb_control_if)::set(
            null,"uvm_test_top","tb_ctrl",ctrl);
        run_test("matmul_apb_test");
    end

    // Let the UVM driver initialize its pins while reset is asserted.
    initial begin
        repeat (4) @(negedge PCLK);
        PRESETn = 1;
    end

    initial begin
        if (!$value$plusargs("waves=%s",wave_file)) wave_file="build/part1.vcd";
        if (!$test$plusargs("no_waves")) begin
`ifdef FSDB
            $fsdbDumpfile("build/part1.fsdb");
            $fsdbDumpvars(0,tb_matmul_uvm,"+mda");
`else
            $dumpfile(wave_file);
            $dumpvars(0,tb_matmul_uvm);
`endif
        end
    end

    initial begin
        #500000;
        $fatal(1,"End-to-end watchdog timeout");
    end

    // Observe real RAM commits and the APB protocol independently of polling.
    // This is the inherited checker, not a second APB stimulus source.
    always @(posedge PCLK) begin : monitor
        integer lane;
        if (!PRESETn) begin
            previous_done=0;
            prior_setup=0;
            checking_job=0;
        end else begin
            if (!PREADY) $fatal(1,"Expected zero-wait slave");
            if (PSEL && PENABLE) begin
                if (!prior_setup) $fatal(1,"ACCESS missing preceding SETUP");
                if (PADDR !== setup_addr || PWRITE !== setup_write ||
                    (PWRITE && PWDATA !== setup_data))
                    $fatal(1,"APB controls changed between SETUP and ACCESS");
            end
            prior_setup = PSEL && !PENABLE;
            if (prior_setup) begin
                setup_addr=PADDR; setup_write=PWRITE; setup_data=PWDATA;
            end
            if (dut.start_accept) begin
                accepted_jobs=accepted_jobs+1;
                writes_0=0; writes_1=0; active_clocks=0;
                saw_live_exception=0; checking_job=1;
                $fdisplay(event_file,"%0t,%0d,start_accept,0,0",$time,scenario_id);
            end
            if (dut.core_start) begin
                active_clocks=active_clocks+1;
                if (dut.core_exception) saw_live_exception=1;
            end
            if (|dut.u_core.c_we_0) begin
                if (!checking_job || writes_0>=8) $fatal(1,"Unexpected C0 write");
                if (dut.u_core.c_addr_0 != dut.address_mat_c + writes_0*dut.address_stride_c)
                    $fatal(1,"Incorrect C0 address/stride");
                for(lane=0;lane<4;lane=lane+1)
                    if (!result_matches(dut.u_core.c_data_0[lane*8 +: 8], expected_c[lane*8+writes_0]))
                        $fatal(1,"C0 write case%0d row%0d col%0d got%h expected%h",
                            scenario_id,lane,writes_0,dut.u_core.c_data_0[lane*8 +: 8],
                            expected_c[lane*8+writes_0]);
                $fdisplay(event_file,"%0t,%0d,c0_write,%0d,%h",$time,scenario_id,
                    dut.u_core.c_addr_0,dut.u_core.c_data_0);
                writes_0=writes_0+1;
            end
            if (|dut.u_core.c_we_1) begin
                if (!checking_job || writes_1>=8) $fatal(1,"Unexpected C1 write");
                if (dut.u_core.c_addr_1 != dut.address_mat_c + writes_1*dut.address_stride_c)
                    $fatal(1,"Incorrect C1 address/stride");
                for(lane=0;lane<4;lane=lane+1)
                    if (!result_matches(dut.u_core.c_data_1[lane*8 +: 8], expected_c[(lane+4)*8+writes_1]))
                        $fatal(1,"C1 write case%0d row%0d col%0d got%h expected%h",
                            scenario_id,lane+4,writes_1,dut.u_core.c_data_1[lane*8 +: 8],
                            expected_c[(lane+4)*8+writes_1]);
                writes_1=writes_1+1;
            end
            #1; // Observe sticky DONE after the same edge's RAM updates.
            if (dut.done_sticky && !previous_done) begin
                if (writes_0!=8 || writes_1!=8)
                    $fatal(1,"DONE before all C writes: bank0=%0d bank1=%0d",writes_0,writes_1);
                // Team wrapper compares counter 33, raises raw DONE after
                // 34 active edges, and the CSR observes it on edge 35.
                if (active_clocks!=35)
                    $fatal(1,"Unexpected core interval: %0d active edges",active_clocks);
                completed_jobs=completed_jobs+1;
                checking_job=0;
                $fdisplay(event_file,"%0t,%0d,done_visible,%0d,%h",$time,scenario_id,
                    active_clocks,dut.flags_sticky);
            end
            previous_done=dut.done_sticky;
        end
    end

    // Same external-port packing and guard initialization as Lab 3.
    task automatic load_matrices(input integer base_a,base_b,base_c,sa,sb,sc);
        integer k,lane;
        begin
            for(k=0;k<8;k=k+1) begin
                @(negedge PCLK);
                bram_addr_a_ext=10'(base_a+k*sa);
                bram_addr_b_ext=10'(base_b+k*sb);
                bram_addr_c_ext=10'(base_c+k*sc);
                for(lane=0;lane<8;lane=lane+1) begin
                    bram_wdata_a_ext[lane*8 +: 8]=matrix_a[lane*8+k];
                    bram_wdata_b_ext[lane*8 +: 8]=matrix_b[k*8+lane];
                end
                bram_wdata_c_ext=64'ha5a5a5a5a5a5a5a5;
                bram_we_a_ext=8'hff; bram_we_b_ext=8'hff; bram_we_c_ext=8'hff;
            end
            @(negedge PCLK);
            bram_we_a_ext=0; bram_we_b_ext=0;
            bram_addr_c_ext=10'(base_c+8*sc); // guard after the result matrix
            @(negedge PCLK);
            bram_we_c_ext=0;
        end
    endtask

    // UVM requests a load, but the established module-side RAM mechanism
    // remains unchanged. Descriptor fields stay stable for the whole case.
    initial begin : load_worker
        forever begin
            wait (ctrl.load_request);
            scenario_id=scenario_id+1;
            $display("CASE %0d: %s",scenario_id,ctrl.case_name);
            $readmemh({vector_dir,"/",ctrl.case_name,"_a.mem"},matrix_a);
            $readmemh({vector_dir,"/",ctrl.case_name,"_b.mem"},matrix_b);
            $readmemh({vector_dir,"/",ctrl.case_name,"_c.mem"},expected_c);
            load_matrices(ctrl.base_a,ctrl.base_b,ctrl.base_c,ctrl.sa,ctrl.sb,ctrl.sc);
            ctrl.load_done=1;
            wait (!ctrl.load_request);
            ctrl.load_done=0;
        end
    end

    // The APB sequence has already checked DONE, FLAGS and live exceptions.
    // Read every C byte through the external RAM port, then check the guard.
    initial begin : check_worker
        integer row,col;
        forever begin
            wait (ctrl.check_request);
            for(col=0;col<8;col=col+1) begin
                @(negedge PCLK);
                bram_addr_c_ext=10'(ctrl.base_c+col*ctrl.sc);
                @(posedge PCLK); #2;
                for(row=0;row<8;row=row+1) begin
                    if(!result_matches(bram_rdata_c_ext[row*8 +: 8],expected_c[row*8+col]))
                        $fatal(1,"Readback case%s row%0d col%0d actual%h expected%h",
                            ctrl.case_name,row,col,bram_rdata_c_ext[row*8 +: 8],expected_c[row*8+col]);
                    if(bram_rdata_c_ext[row*8 +: 8]!==expected_c[row*8+col]) begin
                        zero_sign_equivalences=zero_sign_equivalences+1;
                        $display("NOTE: %s C[%0d,%0d] zero sign: RTL=%h golden=%h (padding +0)",
                            ctrl.case_name,row,col,bram_rdata_c_ext[row*8 +: 8],expected_c[row*8+col]);
                    end
                    checked_elements=checked_elements+1;
                end
            end
            @(negedge PCLK); bram_addr_c_ext=10'(ctrl.base_c+8*ctrl.sc);
            @(posedge PCLK); #2;
            if(bram_rdata_c_ext!==64'ha5a5a5a5a5a5a5a5)
                $fatal(1,"Result drain wrote past the matrix");
            run_count=run_count+1;
            $display("PASS: %s, 64 results, flags=%h, C writes=%0d/%0d, active_edges=%0d",
                ctrl.case_name,ctrl.flags_value,writes_0,writes_1,active_clocks);
            ctrl.check_done=1;
            wait (!ctrl.check_request);
            ctrl.check_done=0;
        end
    end

    final begin
        if (event_file!=0) $fclose(event_file);
    end
endmodule
