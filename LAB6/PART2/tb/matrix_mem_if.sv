`timescale 1ns/1ps

// Packs lane 0 in [31:0] and lane 1 in [63:32] as one 64-bit memory word.
interface matrix_mem_if(input logic clk, reset);
    logic [19:0] addr;
    logic [63:0] data;
    logic [1:0] enable;

endinterface
