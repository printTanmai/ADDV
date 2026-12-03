`timescale 1ns/1ps

// APB-controlled 8x8 accelerator with external A, B, and C memories.
module matmul_apb_mem_top (
    input logic PCLK, PRESETn,
    input logic [15:0] PADDR, PWDATA,
    input logic PWRITE, PSEL, PENABLE,
    output wire [15:0] PRDATA,
    output wire PREADY,

    output wire [19:0] a_addr,
    input  logic [63:0] a_data,
    output wire [1:0] a_mem_access,
    output wire [19:0] b_addr,
    input  logic [63:0] b_data,
    output wire [1:0] b_mem_access,
    output wire [19:0] c_addr,
    output wire [63:0] c_data_out,
    output wire [1:0] c_data_available
);
    wire [9:0] address_mat_a, address_mat_b, address_mat_c;
    wire [7:0] address_stride_a, address_stride_b, address_stride_c;
    wire core_start, core_reset, core_done, core_exception;
    wire busy, start_accept, done_sticky;
    wire [15:0] flags_sticky;
    wire [31:0] a_data_0 = a_data[31:0];
    wire [31:0] a_data_1 = a_data[63:32];
    wire [31:0] b_data_0 = b_data[31:0];
    wire [31:0] b_data_1 = b_data[63:32];
    wire [9:0] a_addr_0, a_addr_1, b_addr_0, b_addr_1;
    wire [9:0] c_addr_0, c_addr_1;
    wire [31:0] c_data_0, c_data_1;
    wire a_access_0, a_access_1, b_access_0, b_access_1;
    wire c_valid_0, c_valid_1;

    apb_matmul_csr u_csr (
        .PCLK, .PRESETn, .PADDR, .PWRITE, .PSEL, .PENABLE, .PWDATA,
        .PRDATA, .PREADY, .core_done, .core_exception,
        .core_start, .core_reset, .address_mat_a, .address_mat_b,
        .address_mat_c, .address_stride_a, .address_stride_b,
        .address_stride_c, .busy, .start_accept, .done_sticky, .flags_sticky
    );

    matmul_8x8_systolic u_array (
        .clk(PCLK), .reset(core_reset), .pe_reset(core_reset),
        .start_mat_mul(core_start), .done_mat_mul(core_done),
        .exception(core_exception),
        .address_mat_a, .address_mat_b, .address_mat_c,
        .address_stride_a, .address_stride_b, .address_stride_c,
        .a_data_0, .a_data_1, .b_data_0, .b_data_1,
        .a_addr_0, .a_addr_1, .b_addr_0, .b_addr_1,
        .c_addr_0, .c_addr_1, .c_data_0, .c_data_1,
        .c_data_available_0(c_valid_0), .c_data_available_1(c_valid_1),
        .a_mem_access_0(a_access_0), .a_mem_access_1(a_access_1),
        .b_mem_access_0(b_access_0), .b_mem_access_1(b_access_1)
    );

    assign a_addr = {a_addr_1, a_addr_0};
    assign b_addr = {b_addr_1, b_addr_0};
    assign a_mem_access = {a_access_1, a_access_0};
    assign b_mem_access = {b_access_1, b_access_0};
    assign c_addr = {c_addr_1, c_addr_0};
    assign c_data_out = {c_data_1, c_data_0};
    assign c_data_available = {c_valid_1, c_valid_0};
endmodule
