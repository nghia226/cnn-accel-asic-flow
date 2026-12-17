`timescale 1ns/1ps
`include "common.v"

// Weight RAM: 8192 entries x 16 bits implemented with four Nangate45
// fakeram45_1024x32 hard macros.
//
// Each 1024x32 macro row stores two 16-bit weight words: word address a maps
// to macro a[12:11], row a[10:1] and half a[0] (low 16 bits for a[0]=0, high
// 16 bits for a[0]=1).  The write mask selects the addressed half only.
// Read latency is one clock, matching the previous behavioural model.
module WeightRAM (
    input  wire                                  clk,

    input  wire                                  load_en,
    input  wire                                  load_we,
    input  wire [`WEIGHT_ADDR_BITS-1:0]          load_addr,
    input  wire [`WORD_BITS-1:0]                 load_data,

    input  wire                                  read_en,
    input  wire [`WEIGHT_ADDR_BITS-1:0]          read_addr,
    output reg  signed [`WORD_BITS-1:0]          read_data
);

    wire [31:0] rd_out [0:3];

    wire load_fire = load_en && load_we;

    genvar macro_index;
    generate
        for (macro_index = 0; macro_index < 4;
             macro_index = macro_index + 1) begin : gen_ram
            localparam [1:0] MACRO_ID = macro_index;
            wire        macro_we = load_fire && (load_addr[12:11] == MACRO_ID);
            wire        macro_re = read_en && (read_addr[12:11] == MACRO_ID);
            wire        macro_ce = macro_we || macro_re;
            wire [9:0]  macro_addr = macro_we ? load_addr[10:1]
                                              : read_addr[10:1];
            wire [31:0] macro_wdata = {load_data, load_data};
            wire [31:0] macro_wmask = load_addr[0] ? 32'hFFFF0000
                                                   : 32'h0000FFFF;

            fakeram45_1024x32 u_ram (
                .clk        (clk),
                .ce_in      (macro_ce),
                .we_in      (macro_we),
                .addr_in    (macro_addr),
                .wd_in      (macro_wdata),
                .w_mask_in  (macro_wmask),
                .rd_out     (rd_out[macro_index])
            );
        end
    endgenerate

    reg [1:0] read_macro_rg;
    reg       read_half_rg;

    always @(posedge clk) begin
        if (read_en) begin
            read_macro_rg <= read_addr[12:11];
            read_half_rg  <= read_addr[0];
        end
    end

    always @(*) begin
        case (read_macro_rg)
            2'd0: read_data = read_half_rg ? $signed(rd_out[0][31:16])
                                           : $signed(rd_out[0][15:0]);
            2'd1: read_data = read_half_rg ? $signed(rd_out[1][31:16])
                                           : $signed(rd_out[1][15:0]);
            2'd2: read_data = read_half_rg ? $signed(rd_out[2][31:16])
                                           : $signed(rd_out[2][15:0]);
            default:
                  read_data = read_half_rg ? $signed(rd_out[3][31:16])
                                           : $signed(rd_out[3][15:0]);
        endcase
    end

endmodule
