`timescale 1ns/1ps
`include "common.v"

// Sequential Group-0 readback. The 1280 words are emitted in row-major order:
// index = row*20 + bank. valid/data/index remain stable until data_ready.
//
// Verilog-2001 ports: the 20 lanes are packed into one vector, lane i in
// bits [i*WORD_BITS +: WORD_BITS].
module LDM_Readback_v3 (
    input  wire                                  CLK,
    input  wire                                  RST,

    input  wire                                  allow_start,
    input  wire                                  clear_done,
    input  wire                                  read_start,
    output wire                                  read_start_ready,

    output wire                                  read_valid,
    input  wire                                  data_ready,
    output wire signed [`WORD_BITS-1:0]          read_data,
    output wire [10:0]                           read_index,
    output reg                                   read_done,

    output wire                                  active,
    output wire [`LDM_ADDR_BITS-1:0]             ldm_read_addr,
    input  wire [`LDM_COUNT*`WORD_BITS-1:0]      ldm_row_data
);

    localparam [4:0] LAST_BANK = `LDM_COUNT - 1;
    localparam [`LDM_ADDR_BITS-1:0] LAST_ROW = 6'd63;

    reg                                           active_rg;
    reg [4:0]                                     bank_rg;
    reg [`LDM_ADDR_BITS-1:0]                      row_rg;
    reg [10:0]                                    index_rg;

    wire signed [`WORD_BITS-1:0] ldm_row_data_lane [0:`LDM_COUNT-1];

    genvar flat_lane;
    generate
        for (flat_lane = 0; flat_lane < `LDM_COUNT;
             flat_lane = flat_lane + 1) begin : gen_flat
            assign ldm_row_data_lane[flat_lane] =
                ldm_row_data[flat_lane*`WORD_BITS +: `WORD_BITS];
        end
    endgenerate

    wire read_fire = active_rg && data_ready;

    assign read_start_ready = allow_start && !active_rg;
    assign read_valid       = active_rg;
    assign active           = active_rg;
    assign ldm_read_addr    = row_rg;
    assign read_data        = ldm_row_data_lane[bank_rg];
    assign read_index       = index_rg;

    always @(posedge CLK or negedge RST) begin
        if (~RST) begin
            active_rg <= 1'b0;
            bank_rg   <= 0;
            row_rg    <= 0;
            index_rg  <= 0;
            read_done <= 1'b0;
        end
        else begin
            if (clear_done) begin
                active_rg <= 1'b0;
                read_done <= 1'b0;
            end
            else if (read_start && read_start_ready) begin
                active_rg <= 1'b1;
                bank_rg   <= 0;
                row_rg    <= 0;
                index_rg  <= 0;
                read_done <= 1'b0;
            end
            else if (read_fire) begin
                if ((row_rg == LAST_ROW) && (bank_rg == LAST_BANK)) begin
                    active_rg <= 1'b0;
                    read_done <= 1'b1;
                end
                else begin
                    index_rg <= index_rg + 1'b1;
                    if (bank_rg == LAST_BANK) begin
                        bank_rg <= 0;
                        row_rg  <= row_rg + 1'b1;
                    end
                    else
                        bank_rg <= bank_rg + 1'b1;
                end
            end
        end
    end

endmodule
