`timescale 1ns/1ps
`include "common.v"

// Four-group, 20-bank LDM for the sequential-row FeatureReadEngine_v3.
//
// Storage is unchanged from the previous LDM system: every group contains
// twenty LUTRAM64_2R1W banks.  The read interface is simplified because all
// banks now read the same row address.  Writes remain independently addressed
// so the original interleaved input loader can be retained.
//
// Current contexts never select the same group for primary and secondary
// reads.  Port 0 is therefore routed to either primary or secondary according
// to the selected group; port 1 is reserved for the primary group.
//
// Verilog-2001 ports: the 20 lanes are packed into one vector, lane i in
// bits [i*WORD_BITS +: WORD_BITS] (addresses: [i*LDM_ADDR_BITS +: LDM_ADDR_BITS]).
module LDM_System_v3 (
    input  wire                                      CLK,

    input  wire [`LDM_GROUP_BITS-1:0]                primary_rd_group,
    input  wire [`LDM_ADDR_BITS-1:0]                 primary_rd_addr_0,
    input  wire [`LDM_ADDR_BITS-1:0]                 primary_rd_addr_1,
    output wire [`LDM_COUNT*`WORD_BITS-1:0]          primary_rd_data_0,
    output wire [`LDM_COUNT*`WORD_BITS-1:0]          primary_rd_data_1,

    input  wire [`LDM_GROUP_BITS-1:0]                secondary_rd_group,
    input  wire [`LDM_ADDR_BITS-1:0]                 secondary_rd_addr,
    output wire [`LDM_COUNT*`WORD_BITS-1:0]          secondary_rd_data,

    input  wire [`LDM_GROUP_BITS-1:0]                wr_group,
    input  wire [`LDM_COUNT-1:0]                     wr_en,
    input  wire [`LDM_COUNT*`LDM_ADDR_BITS-1:0]      wr_addr,
    input  wire [`LDM_COUNT*`WORD_BITS-1:0]          wr_data
);

    wire [`LDM_ADDR_BITS-1:0] group_rd_addr_0
        [0:`LDM_GROUP_COUNT-1];
    wire [`LDM_ADDR_BITS-1:0] group_rd_addr_1
        [0:`LDM_GROUP_COUNT-1];
    // Flattened [group][bank] storage: index = group*LDM_COUNT + bank.
    wire signed [`WORD_BITS-1:0] group_rd_data_0
        [0:`LDM_GROUP_COUNT*`LDM_COUNT-1];
    wire signed [`WORD_BITS-1:0] group_rd_data_1
        [0:`LDM_GROUP_COUNT*`LDM_COUNT-1];

    wire [`LDM_ADDR_BITS-1:0] wr_addr_lane [0:`LDM_COUNT-1];
    wire [`WORD_BITS-1:0]     wr_data_lane [0:`LDM_COUNT-1];

    reg signed [`WORD_BITS-1:0] primary_rd_data_0_lane [0:`LDM_COUNT-1];
    reg signed [`WORD_BITS-1:0] primary_rd_data_1_lane [0:`LDM_COUNT-1];
    reg signed [`WORD_BITS-1:0] secondary_rd_data_lane [0:`LDM_COUNT-1];

    genvar group_index;
    genvar bank_index;

    generate
        for (bank_index = 0; bank_index < `LDM_COUNT;
             bank_index = bank_index + 1) begin : gen_wr_flat
            assign wr_addr_lane[bank_index] =
                wr_addr[bank_index*`LDM_ADDR_BITS +: `LDM_ADDR_BITS];
            assign wr_data_lane[bank_index] =
                wr_data[bank_index*`WORD_BITS +: `WORD_BITS];
        end
    endgenerate

    generate
        for (bank_index = 0; bank_index < `LDM_COUNT;
             bank_index = bank_index + 1) begin : gen_rd_flat
            assign primary_rd_data_0[bank_index*`WORD_BITS +: `WORD_BITS] =
                primary_rd_data_0_lane[bank_index];
            assign primary_rd_data_1[bank_index*`WORD_BITS +: `WORD_BITS] =
                primary_rd_data_1_lane[bank_index];
            assign secondary_rd_data[bank_index*`WORD_BITS +: `WORD_BITS] =
                secondary_rd_data_lane[bank_index];
        end
    endgenerate

    generate
        for (group_index = 0; group_index < `LDM_GROUP_COUNT;
             group_index = group_index + 1) begin : gen_group
            assign group_rd_addr_0[group_index] =
                (primary_rd_group == group_index) ? primary_rd_addr_0 :
                (secondary_rd_group == group_index) ? secondary_rd_addr :
                {`LDM_ADDR_BITS{1'b0}};

            assign group_rd_addr_1[group_index] =
                (primary_rd_group == group_index) ? primary_rd_addr_1 :
                {`LDM_ADDR_BITS{1'b0}};

            for (bank_index = 0; bank_index < `LDM_COUNT;
                 bank_index = bank_index + 1) begin : gen_bank
                LUTRAM64_2R1W bank (
                    .CLK       (CLK),
                    .rd_addr_0 (group_rd_addr_0[group_index]),
                    .rd_addr_1 (group_rd_addr_1[group_index]),
                    .rd_data_0 (group_rd_data_0[group_index*`LDM_COUNT +
                                               bank_index]),
                    .rd_data_1 (group_rd_data_1[group_index*`LDM_COUNT +
                                               bank_index]),
                    .wr_en     (wr_en[bank_index] &&
                                (wr_group == group_index)),
                    .wr_addr   (wr_addr_lane[bank_index]),
                    .wr_data   (wr_data_lane[bank_index])
                );
            end
        end
    endgenerate

    integer output_bank_index;
    always @(*) begin
        for (output_bank_index = 0; output_bank_index < `LDM_COUNT;
             output_bank_index = output_bank_index + 1) begin
            primary_rd_data_0_lane[output_bank_index] =
                group_rd_data_0[primary_rd_group*`LDM_COUNT +
                                output_bank_index];
            primary_rd_data_1_lane[output_bank_index] =
                group_rd_data_1[primary_rd_group*`LDM_COUNT +
                                output_bank_index];
            secondary_rd_data_lane[output_bank_index] =
                group_rd_data_0[secondary_rd_group*`LDM_COUNT +
                                output_bank_index];
        end
    end

endmodule
