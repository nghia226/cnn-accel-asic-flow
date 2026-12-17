`timescale 1ns/1ps
`include "common.v"

// Twenty preserved ALU instances plus a matching two-register metadata path.
// Metadata is sampled with the ALU input and reaches stage 2 on the same edge
// that ALU.Valid_out/result_data are produced.
//
// Verilog-2001 ports: the 20 lanes are packed into one vector, lane i in
// bits [i*WORD_BITS +: WORD_BITS].
module ALU_Array_v3 (
    input  wire                                    CLK,
    input  wire                                    RST,

    input  wire                                    operand_valid,
    input  wire [`ALU_CFG_BITS-2:0]                operand_alu_op,
    input  wire                                    operand_s2_valid,
    input  wire                                    operand_relu_en,
    input  wire [`LDM_COUNT*`WORD_BITS-1:0]        operand_s0,
    input  wire [`LDM_COUNT*`WORD_BITS-1:0]        operand_s1,
    input  wire [`LDM_COUNT*`WORD_BITS-1:0]        operand_s2,

    input  wire                                    meta_block_last,
    input  wire                                    meta_context_last,
    input  wire [`LDM_GROUP_BITS-1:0]              meta_dest_group,
    input  wire [`LDM_ADDR_BITS-1:0]               meta_write_addr,

    output wire [`LDM_COUNT*`WORD_BITS-1:0]        result_data,
    output wire                                    result_valid,
    output wire                                    result_block_last,
    output wire                                    result_context_last,
    output wire [`LDM_GROUP_BITS-1:0]              result_dest_group,
    output wire [`LDM_ADDR_BITS-1:0]               result_write_addr
);

    wire [`LDM_COUNT-1:0] lane_valid;
    wire signed [`WORD_BITS-1:0] operand_s0_lane [0:`LDM_COUNT-1];
    wire signed [`WORD_BITS-1:0] operand_s1_lane [0:`LDM_COUNT-1];
    wire signed [`WORD_BITS-1:0] operand_s2_lane [0:`LDM_COUNT-1];
    wire signed [`WORD_BITS-1:0] result_data_lane [0:`LDM_COUNT-1];

    reg meta_valid_stage_1;
    reg meta_valid_stage_2;
    reg meta_block_last_stage_1;
    reg meta_block_last_stage_2;
    reg meta_context_last_stage_1;
    reg meta_context_last_stage_2;
    reg [`LDM_GROUP_BITS-1:0] meta_dest_group_stage_1;
    reg [`LDM_GROUP_BITS-1:0] meta_dest_group_stage_2;
    reg [`LDM_ADDR_BITS-1:0] meta_write_addr_stage_1;
    reg [`LDM_ADDR_BITS-1:0] meta_write_addr_stage_2;

    genvar lane_index;
    generate
        for (lane_index = 0; lane_index < `LDM_COUNT;
             lane_index = lane_index + 1) begin : gen_flat
            assign operand_s0_lane[lane_index] =
                operand_s0[lane_index*`WORD_BITS +: `WORD_BITS];
            assign operand_s1_lane[lane_index] =
                operand_s1[lane_index*`WORD_BITS +: `WORD_BITS];
            assign operand_s2_lane[lane_index] =
                operand_s2[lane_index*`WORD_BITS +: `WORD_BITS];
            assign result_data[lane_index*`WORD_BITS +: `WORD_BITS] =
                result_data_lane[lane_index];
        end
    endgenerate

    generate
        for (lane_index = 0; lane_index < `LDM_COUNT;
             lane_index = lane_index + 1) begin : gen_alu_lane
            ALU alu (
                .CLK         (CLK),
                .RST         (RST),
                .En_in       (operand_valid),
                .CFG_in      (operand_alu_op),
                .ReLU_en_in  (operand_relu_en),
                .S0_valid_in (operand_valid),
                .S0_in       (operand_s0_lane[lane_index]),
                .S1_valid_in (operand_valid),
                .S1_in       (operand_s1_lane[lane_index]),
                .S2_valid_in (operand_s2_valid),
                .S2_in       (operand_s2_lane[lane_index]),
                .D0_out      (result_data_lane[lane_index]),
                .Valid_out   (lane_valid[lane_index])
            );
        end
    endgenerate

    always @(posedge CLK or negedge RST) begin
        if (~RST) begin
            meta_valid_stage_1        <= 1'b0;
            meta_valid_stage_2        <= 1'b0;
            meta_block_last_stage_1   <= 1'b0;
            meta_block_last_stage_2   <= 1'b0;
            meta_context_last_stage_1 <= 1'b0;
            meta_context_last_stage_2 <= 1'b0;
            meta_dest_group_stage_1   <= 0;
            meta_dest_group_stage_2   <= 0;
            meta_write_addr_stage_1   <= 0;
            meta_write_addr_stage_2   <= 0;
        end
        else begin
            meta_valid_stage_1        <= operand_valid;
            meta_valid_stage_2        <= meta_valid_stage_1;
            meta_block_last_stage_1   <= meta_block_last;
            meta_block_last_stage_2   <= meta_block_last_stage_1;
            meta_context_last_stage_1 <= meta_context_last;
            meta_context_last_stage_2 <= meta_context_last_stage_1;
            meta_dest_group_stage_1   <= meta_dest_group;
            meta_dest_group_stage_2   <= meta_dest_group_stage_1;
            meta_write_addr_stage_1   <= meta_write_addr;
            meta_write_addr_stage_2   <= meta_write_addr_stage_1;
        end
    end

    assign result_valid = (&lane_valid) && meta_valid_stage_2;
    assign result_block_last = meta_block_last_stage_2;
    assign result_context_last = meta_context_last_stage_2;
    assign result_dest_group = meta_dest_group_stage_2;
    assign result_write_addr = meta_write_addr_stage_2;

endmodule
