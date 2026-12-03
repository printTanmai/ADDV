`timescale 1ns/1ps

// Pack the two 32-bit memory banks into one logical interface.
interface matrix_mem_if(input logic clk, reset);
    logic [19:0] addr;
    logic [63:0] data;
    logic [1:0] enable;

endinterface
