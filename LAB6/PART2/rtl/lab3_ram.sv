`timescale 1ns/1ps

// Synchronous 1K x 32 dual-port RAM. Contents are not reset.
module lab3_ram (
    input  logic        clk,
    input  logic [9:0]  addr0,
    input  logic [31:0] d0,
    input  logic [3:0]  we0,
    output logic [31:0] q0,
    input  logic [9:0]  addr1,
    input  logic [31:0] d1,
    input  logic [3:0]  we1,
    output logic [31:0] q1
);
    logic [31:0] ram [0:1023];

    // Accelerator port; reads return old data during a write.
    always @(posedge clk) begin
        for (integer lane = 0; lane < 4; lane = lane + 1)
            if (we0[lane])
                ram[addr0][lane*8 +: 8] <= d0[lane*8 +: 8];
        q0 <= ram[addr0];
    end

    // External matrix load and readback port.
    always @(posedge clk) begin
        for (integer lane = 0; lane < 4; lane = lane + 1)
            if (we1[lane])
                ram[addr1][lane*8 +: 8] <= d1[lane*8 +: 8];
        q1 <= ram[addr1];
    end
endmodule
