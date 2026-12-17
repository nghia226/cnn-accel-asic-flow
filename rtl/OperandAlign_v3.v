`timescale 1ns/1ps
`include "common.v"

// Combinational operand routing between FeatureReadEngine/parameter RAMs and
// the preserved ALU interface. All source values are already registered and
// aligned for the same accepted request; this block intentionally adds no FF.
//
// Verilog-2001 ports: the 20 lanes are packed into one vector, lane i in
// bits [i*WORD_BITS +: WORD_BITS].
module OperandAlign_v3 (
    input  wire                                    feature_valid,
    input  wire                                    issue_valid,
    input  wire [`ALU_CFG_BITS-2:0]                issue_alu_op,
    input  wire                                    issue_s2_valid,
    input  wire                                    issue_relu_en,

    input  wire [`LDM_COUNT*`WORD_BITS-1:0]        feature_data_0,
    input  wire [`LDM_COUNT*`WORD_BITS-1:0]        feature_data_1,
    input  wire [`LDM_COUNT*`WORD_BITS-1:0]        feature_data_2,
    input  wire signed [`WORD_BITS-1:0]            weight_data,
    input  wire signed [`WORD_BITS-1:0]            bias_data,

    output reg                                     operand_valid,
    output reg [`ALU_CFG_BITS-2:0]                 operand_alu_op,
    output reg                                     operand_s2_valid,
    output reg                                     operand_relu_en,
    output wire [`LDM_COUNT*`WORD_BITS-1:0]        operand_s0,
    output wire [`LDM_COUNT*`WORD_BITS-1:0]        operand_s1,
    output wire [`LDM_COUNT*`WORD_BITS-1:0]        operand_s2
);

    wire signed [`WORD_BITS-1:0] feature_data_0_lane [0:`LDM_COUNT-1];
    wire signed [`WORD_BITS-1:0] feature_data_1_lane [0:`LDM_COUNT-1];
    wire signed [`WORD_BITS-1:0] feature_data_2_lane [0:`LDM_COUNT-1];
    reg  signed [`WORD_BITS-1:0] operand_s0_lane [0:`LDM_COUNT-1];
    reg  signed [`WORD_BITS-1:0] operand_s1_lane [0:`LDM_COUNT-1];
    reg  signed [`WORD_BITS-1:0] operand_s2_lane [0:`LDM_COUNT-1];

    genvar flat_lane;
    generate
        for (flat_lane = 0; flat_lane < `LDM_COUNT;
             flat_lane = flat_lane + 1) begin : gen_flat
            assign feature_data_0_lane[flat_lane] =
                feature_data_0[flat_lane*`WORD_BITS +: `WORD_BITS];
            assign feature_data_1_lane[flat_lane] =
                feature_data_1[flat_lane*`WORD_BITS +: `WORD_BITS];
            assign feature_data_2_lane[flat_lane] =
                feature_data_2[flat_lane*`WORD_BITS +: `WORD_BITS];
            assign operand_s0[flat_lane*`WORD_BITS +: `WORD_BITS] =
                operand_s0_lane[flat_lane];
            assign operand_s1[flat_lane*`WORD_BITS +: `WORD_BITS] =
                operand_s1_lane[flat_lane];
            assign operand_s2[flat_lane*`WORD_BITS +: `WORD_BITS] =
                operand_s2_lane[flat_lane];
        end
    endgenerate

    integer lane_index;
    always @(*) begin
        operand_valid    = feature_valid && issue_valid;
        operand_alu_op   = issue_alu_op;
        operand_s2_valid = operand_valid && issue_s2_valid;
        operand_relu_en  = operand_valid && issue_relu_en;

        for (lane_index = 0; lane_index < `LDM_COUNT;
             lane_index = lane_index + 1) begin
            operand_s0_lane[lane_index] = {`WORD_BITS{1'b0}};
            operand_s1_lane[lane_index] = {`WORD_BITS{1'b0}};
            operand_s2_lane[lane_index] = {`WORD_BITS{1'b0}};
            case (issue_alu_op)
                `EXE_MAC: begin
                    operand_s0_lane[lane_index] = feature_data_0_lane[lane_index];
                    operand_s1_lane[lane_index] = weight_data;
                    operand_s2_lane[lane_index] = bias_data;
                end
                `EXE_MP: begin
                    operand_s0_lane[lane_index] = feature_data_0_lane[lane_index];
                    operand_s1_lane[lane_index] = feature_data_1_lane[lane_index];
                    operand_s2_lane[lane_index] = feature_data_2_lane[lane_index];
                end
                `EXE_ADD: begin
                    operand_s0_lane[lane_index] = feature_data_0_lane[lane_index];
                    // ALU.v forces S1 to fixed-point 1.0 for EXE_ADD.
                    operand_s1_lane[lane_index] = {`WORD_BITS{1'b0}};
                    operand_s2_lane[lane_index] = feature_data_2_lane[lane_index];
                end
            endcase
        end
    end

endmodule
