`timescale 1ns/1ps
module tb_matmul_part2;
    import uvm_pkg::*;
    import lab6_part2_pkg::*;
    logic PCLK=0;
    logic PRESETn=0;
    always #5 PCLK=~PCLK;
    apb_if apb(PCLK,PRESETn);
    matrix_mem_if a_mem(PCLK,!PRESETn);
    matrix_mem_if b_mem(PCLK,!PRESETn);
    matrix_mem_if c_mem(PCLK,!PRESETn);

    wire [15:0] PRDATA;
    wire PREADY;
    assign apb.PRDATA=PRDATA;
    assign apb.PREADY=PREADY;

    matmul_apb_mem_top dut (
        .PCLK(PCLK), .PRESETn(PRESETn),
        .PADDR(apb.PADDR), .PWRITE(apb.PWRITE), .PSEL(apb.PSEL),
        .PENABLE(apb.PENABLE), .PWDATA(apb.PWDATA), .PRDATA(PRDATA), .PREADY(PREADY),
        .a_addr(a_mem.addr), .a_data(a_mem.data), .a_mem_access(a_mem.enable),
        .b_addr(b_mem.addr), .b_data(b_mem.data), .b_mem_access(b_mem.enable),
        .c_addr(c_mem.addr), .c_data_out(c_mem.data), .c_data_available(c_mem.enable)
    );

    initial begin
        uvm_config_db#(virtual apb_if)::set(null,"uvm_test_top","apb_vif",apb);
        uvm_config_db#(virtual matrix_mem_if)::set(null,"uvm_test_top","a_vif",a_mem);
        uvm_config_db#(virtual matrix_mem_if)::set(null,"uvm_test_top","b_vif",b_mem);
        uvm_config_db#(virtual matrix_mem_if)::set(null,"uvm_test_top","c_vif",c_mem);
        run_test("matmul_part2_test");
    end
    initial begin
        repeat(4) @(negedge PCLK);
        PRESETn=1;
    end
    initial begin
        if (!$test$plusargs("no_waves")) begin
            $dumpfile("build/part2.vcd");
            $dumpvars(0);
        end
    end
    initial begin
        #500000;
        $fatal(1,"Part 2 watchdog timeout");
    end
endmodule
