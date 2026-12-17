`timescale 1ns/1ps
`include "common.v"

// 64 x 16-bit distributed RAM bank.
// In load/write mode, the shared A port is used for writing.
// In execute mode (wr_en=0), A and DPRA provide two independent reads.
// Both read outputs are asynchronous. Pipeline registers are intentionally
// placed later in FeatureReadEngine so inactive LDM groups do not consume FFs.
module LUTRAM64_2R1W (
    input  wire                              CLK,

    input  wire [`LDM_ADDR_BITS-1:0]         rd_addr_0,
    input  wire [`LDM_ADDR_BITS-1:0]         rd_addr_1,
    output wire signed [`WORD_BITS-1:0]      rd_data_0,
    output wire signed [`WORD_BITS-1:0]      rd_data_1,

    input  wire                              wr_en,
    input  wire [`LDM_ADDR_BITS-1:0]         wr_addr,
    input  wire [`WORD_BITS-1:0]             wr_data
);

    (* ram_style = "distributed" *)
    reg [`WORD_BITS-1:0] memory [0:(1 << `LDM_ADDR_BITS)-1];

    wire [`LDM_ADDR_BITS-1:0] port_a_addr;
    assign port_a_addr = wr_en ? wr_addr : rd_addr_0;
    assign rd_data_0   = memory[port_a_addr];
    assign rd_data_1   = memory[rd_addr_1];

    always @(posedge CLK) begin
        if (wr_en)
            memory[port_a_addr] <= wr_data;
    end

endmodule
