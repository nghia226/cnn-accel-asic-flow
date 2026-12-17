`timescale 1ns/1ps
`include "common.v"

// Context RAM: 64 entries x 32 bits.
// Port W is used to load contexts; port R is used by the Controller.
// Both write and read are synchronous to clk. The read output holds its
// previous value while read_en is low.
module ContextRAM (
    input  wire                         clk,

    // Context loading port.
    input  wire                         load_en,
    input  wire                         load_we,
    input  wire [`CRAM_ADDR_BITS-1:0]   load_addr,
    input  wire [`CTX_BITS-1:0]         load_data,

    // Controller read port.
    input  wire                         read_en,
    input  wire [`CRAM_ADDR_BITS-1:0]   read_addr,
    output reg  [`CTX_BITS-1:0]         read_data
);

    (* ram_style = "distributed" *)
    reg [`CTX_BITS-1:0] memory [0:(1 << `CRAM_ADDR_BITS)-1];

    always @(posedge clk) begin
        if (load_en && load_we)
            memory[load_addr] <= load_data;
    end

    always @(posedge clk) begin
        if (read_en)
            read_data <= memory[read_addr];
    end

endmodule
