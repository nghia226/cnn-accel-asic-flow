`timescale 1ns/1ps
`include "common.v"

// Bias RAM: 256 entries x 16 bits.
// Loading and Controller reads share one clock and are used in separate phases.
module BiasRAM (
    input  wire                          clk,

    input  wire                          load_en,
    input  wire                          load_we,
    input  wire [`BIAS_ADDR_BITS-1:0]    load_addr,
    input  wire [`WORD_BITS-1:0]         load_data,

    input  wire                          read_en,
    input  wire [`BIAS_ADDR_BITS-1:0]    read_addr,
    output reg  signed [`WORD_BITS-1:0]  read_data
);

    (* ram_style = "distributed" *)
    reg [`WORD_BITS-1:0] memory [0:(1 << `BIAS_ADDR_BITS)-1];

    always @(posedge clk) begin
        if (load_en && load_we)
            memory[load_addr] <= load_data;
    end

    always @(posedge clk) begin
        if (read_en)
            read_data <= memory[read_addr];
    end

endmodule
