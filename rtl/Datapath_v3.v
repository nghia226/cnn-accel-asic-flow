`timescale 1ns/1ps
`include "common.v"

// Complete v3 processing datapath. Configuration/parameter/input loading is
// performed before start. During a run, Controller and WriteBack exclusively
// own the LDM datapath; no AXI or processor logic is instantiated here.
module Datapath_v3 #(
    parameter [`CRAM_ADDR_BITS-1:0] LAST_CONTEXT_ADDR = 6'd41
) (
    input  wire                         CLK,
    input  wire                         RST,

    input  wire                         context_load_en,
    input  wire                         context_load_we,
    input  wire [`CRAM_ADDR_BITS-1:0]   context_load_addr,
    input  wire [`CTX_BITS-1:0]         context_load_data,
    input  wire                         weight_load_en,
    input  wire                         weight_load_we,
    input  wire [`WEIGHT_ADDR_BITS-1:0] weight_load_addr,
    input  wire [`WORD_BITS-1:0]        weight_load_data,
    input  wire                         bias_load_en,
    input  wire                         bias_load_we,
    input  wire [`BIAS_ADDR_BITS-1:0]   bias_load_addr,
    input  wire [`WORD_BITS-1:0]        bias_load_data,

    input  wire                         input_load_start,
    input  wire                         input_valid,
    // Pre-quantized signed Q6 word; stored in LDM without conversion.
    input  wire signed [`WORD_BITS-1:0] input_data,
    output wire                         input_ready,
    output wire                         input_load_done,

    input  wire                         start,
    output wire                         start_ready,
    output wire                         busy,
    output wire                         done,

    // Sequential readback of all 1280 words in LDM Group 0 after done.
    input  wire                         readback_start,
    output wire                         readback_start_ready,
    output wire                         readback_valid,
    input  wire                         readback_ready,
    output wire signed [`WORD_BITS-1:0] readback_data,
    output wire [10:0]                  readback_index,
    output wire                         readback_done

`ifdef DATAPATH_OBSERVATION_PORTS
    // Optional verification-only ports. Disabled in the normal synthesis
    // build so that the 20-lane snapshot registers and top-level debug buses
    // do not consume implementation resources. Define
    // DATAPATH_OBSERVATION_PORTS only when these ports are explicitly needed.
    , output wire                         result_write_commit
    , output reg  [`LDM_GROUP_BITS-1:0]   result_write_group
    , output reg  [`LDM_ADDR_BITS-1:0]    result_write_addr
    , output reg  [`LDM_COUNT*`WORD_BITS-1:0] result_write_data
`endif
);
    wire run_start = start && start_ready;

    wire context_read_en;
    wire [`CRAM_ADDR_BITS-1:0] context_read_addr;
    wire [`CTX_BITS-1:0] context_read_data;
    wire feature_req_valid, feature_req_ready;
    wire [`ALU_CFG_BITS-2:0] feature_alu_op;
    wire [`LDM_GROUP_BITS-1:0] feature_source_group;
    wire [`N_BITS-1:0] feature_n_index;
    wire [`Y_BITS-1:0] feature_y_index, feature_y_max;
    wire [`K_BITS-1:0] feature_k_index, feature_k_max;
    wire [`J_BITS-1:0] feature_j_index, feature_j_max;
    wire [`PAD_BITS-1:0] feature_pad_left;
    wire feature_stride;
    wire weight_read_en, bias_read_en;
    wire [`WEIGHT_ADDR_BITS-1:0] weight_read_addr;
    wire [`BIAS_ADDR_BITS-1:0] bias_read_addr;
    wire signed [`WORD_BITS-1:0] weight_read_data, bias_read_data;
    wire issue_valid, issue_s2_valid, issue_relu_en;
    wire issue_block_last, issue_context_last;
    wire [`ALU_CFG_BITS-2:0] issue_alu_op;
    wire [`LDM_GROUP_BITS-1:0] issue_dest_group;
    wire [`LDM_ADDR_BITS-1:0] issue_write_addr;

    wire [`LDM_GROUP_BITS-1:0] primary_rd_group, secondary_rd_group;
    wire [`LDM_ADDR_BITS-1:0] primary_rd_addr_0, primary_rd_addr_1;
    wire [`LDM_ADDR_BITS-1:0] secondary_rd_addr;
    wire [`LDM_GROUP_BITS-1:0] ldm_primary_rd_group;
    wire [`LDM_ADDR_BITS-1:0] ldm_primary_rd_addr_0;
    wire [`LDM_ADDR_BITS-1:0] ldm_primary_rd_addr_1;
    wire [`LDM_COUNT*`WORD_BITS-1:0] primary_rd_data_0;
    wire [`LDM_COUNT*`WORD_BITS-1:0] primary_rd_data_1;
    wire [`LDM_COUNT*`WORD_BITS-1:0] secondary_rd_data;
    wire [`LDM_COUNT*`WORD_BITS-1:0] feature_data_0;
    wire [`LDM_COUNT*`WORD_BITS-1:0] feature_data_1;
    wire [`LDM_COUNT*`WORD_BITS-1:0] feature_data_2;
    wire feature_valid;

    wire operand_valid, operand_s2_valid, operand_relu_en;
    wire [`ALU_CFG_BITS-2:0] operand_alu_op;
    wire [`LDM_COUNT*`WORD_BITS-1:0] operand_s0;
    wire [`LDM_COUNT*`WORD_BITS-1:0] operand_s1;
    wire [`LDM_COUNT*`WORD_BITS-1:0] operand_s2;
    wire [`LDM_COUNT*`WORD_BITS-1:0] alu_result_data;
    wire alu_result_valid, alu_result_block_last, alu_result_context_last;
    wire [`LDM_GROUP_BITS-1:0] alu_result_dest_group;
    wire [`LDM_ADDR_BITS-1:0] alu_result_write_addr;

    wire [`LDM_COUNT-1:0] loader_wr_en, writeback_wr_en, ldm_wr_en;
    wire [`LDM_COUNT*`LDM_ADDR_BITS-1:0] loader_wr_addr;
    wire [`LDM_COUNT*`LDM_ADDR_BITS-1:0] writeback_wr_addr;
    wire [`LDM_COUNT*`LDM_ADDR_BITS-1:0] ldm_wr_addr;
    wire [`LDM_COUNT*`WORD_BITS-1:0] loader_wr_data;
    wire [`LDM_COUNT*`WORD_BITS-1:0] writeback_wr_data;
    wire [`LDM_COUNT*`WORD_BITS-1:0] ldm_wr_data;
    wire [`LDM_GROUP_BITS-1:0] writeback_wr_group;
    wire writeback_commit;
    wire context_commit_done;
    wire readback_active;
    wire [`LDM_ADDR_BITS-1:0] readback_ldm_addr;
    wire safe_input_load_start;
    reg result_available;

    assign safe_input_load_start = input_load_start && !busy &&
                                   !readback_active;
    assign start_ready = input_load_done && !busy && !input_ready &&
                         !readback_active;
    assign ldm_primary_rd_group  = readback_active ?
                                   {`LDM_GROUP_BITS{1'b0}} :
                                   primary_rd_group;
    assign ldm_primary_rd_addr_0 = readback_active ? readback_ldm_addr :
                                   primary_rd_addr_0;
    assign ldm_primary_rd_addr_1 = readback_active ? readback_ldm_addr :
                                   primary_rd_addr_1;

    always @(posedge CLK or negedge RST) begin
        if (~RST)
            result_available <= 1'b0;
        else if (safe_input_load_start || run_start)
            result_available <= 1'b0;
        else if (done)
            result_available <= 1'b1;
    end

    assign ldm_wr_addr = busy ? writeback_wr_addr : loader_wr_addr;
    assign ldm_wr_data = busy ? writeback_wr_data : loader_wr_data;
    assign ldm_wr_en = busy ? writeback_wr_en : loader_wr_en;

`ifdef DATAPATH_OBSERVATION_PORTS
    // Optional debug snapshot. This entire register bank is absent unless
    // DATAPATH_OBSERVATION_PORTS is defined.
    assign result_write_commit = writeback_commit;
    integer result_lane;
    always @(posedge CLK or negedge RST) begin
        if (~RST) begin
            result_write_group <= 0;
            result_write_addr  <= 0;
            result_write_data  <= 0;
        end else if (writeback_wr_en[0]) begin
            result_write_group <= writeback_wr_group;
            result_write_addr  <= writeback_wr_addr[0 +: `LDM_ADDR_BITS];
            result_write_data  <= writeback_wr_data;
        end
    end
`endif

    InputLoader input_loader (
        .CLK(CLK), .RST(RST), .load_start(safe_input_load_start),
        .input_valid(input_valid), .input_data(input_data),
        .input_ready(input_ready), .load_done(input_load_done),
        .ldm_wr_en(loader_wr_en), .ldm_wr_addr(loader_wr_addr),
        .ldm_wr_data(loader_wr_data)
    );
    ContextRAM context_ram (
        .clk(CLK), .load_en(context_load_en), .load_we(context_load_we),
        .load_addr(context_load_addr), .load_data(context_load_data),
        .read_en(context_read_en), .read_addr(context_read_addr),
        .read_data(context_read_data)
    );
    WeightRAM weight_ram (
        .clk(CLK), .load_en(weight_load_en), .load_we(weight_load_we),
        .load_addr(weight_load_addr), .load_data(weight_load_data),
        .read_en(weight_read_en), .read_addr(weight_read_addr),
        .read_data(weight_read_data)
    );
    BiasRAM bias_ram (
        .clk(CLK), .load_en(bias_load_en), .load_we(bias_load_we),
        .load_addr(bias_load_addr), .load_data(bias_load_data),
        .read_en(bias_read_en), .read_addr(bias_read_addr),
        .read_data(bias_read_data)
    );
    Controller_v3 #(.LAST_CONTEXT_ADDR(LAST_CONTEXT_ADDR)) controller (
        .CLK(CLK), .RST(RST), .start(run_start), .busy(busy), .done(done),
        .context_read_en(context_read_en), .context_read_addr(context_read_addr),
        .context_read_data(context_read_data), .feature_req_valid(feature_req_valid),
        .feature_req_ready(feature_req_ready), .feature_alu_op(feature_alu_op),
        .feature_source_group(feature_source_group), .feature_n_index(feature_n_index),
        .feature_y_index(feature_y_index), .feature_y_max(feature_y_max),
        .feature_k_index(feature_k_index), .feature_k_max(feature_k_max),
        .feature_j_index(feature_j_index), .feature_j_max(feature_j_max),
        .feature_pad_left(feature_pad_left), .feature_stride(feature_stride),
        .weight_read_en(weight_read_en), .weight_read_addr(weight_read_addr),
        .bias_read_en(bias_read_en), .bias_read_addr(bias_read_addr),
        .issue_valid(issue_valid), .issue_alu_op(issue_alu_op),
        .issue_s2_valid(issue_s2_valid), .issue_relu_en(issue_relu_en),
        .issue_block_last(issue_block_last), .issue_context_last(issue_context_last),
        .issue_dest_group(issue_dest_group), .issue_write_addr(issue_write_addr),
        .context_commit_done(context_commit_done)
    );
    FeatureReadEngine_v3 feature_reader (
        .CLK(CLK), .RST(RST), .req_valid(feature_req_valid), .req_ready(feature_req_ready),
        .alu_op(feature_alu_op), .source_group(feature_source_group),
        .n_index(feature_n_index), .y_index(feature_y_index), .y_max(feature_y_max),
        .k_index(feature_k_index), .k_max(feature_k_max),
        .j_index(feature_j_index), .j_max(feature_j_max),
        .pad_left(feature_pad_left), .stride(feature_stride),
        .primary_rd_group(primary_rd_group), .primary_rd_addr_0(primary_rd_addr_0),
        .primary_rd_addr_1(primary_rd_addr_1), .primary_rd_data_0(primary_rd_data_0),
        .primary_rd_data_1(primary_rd_data_1), .secondary_rd_group(secondary_rd_group),
        .secondary_rd_addr(secondary_rd_addr), .secondary_rd_data(secondary_rd_data),
        .feature_data_0(feature_data_0), .feature_data_1(feature_data_1),
        .feature_data_2(feature_data_2), .feature_valid(feature_valid)
    );
    LDM_System_v3 ldm (
        .CLK(CLK), .primary_rd_group(ldm_primary_rd_group),
        .primary_rd_addr_0(ldm_primary_rd_addr_0),
        .primary_rd_addr_1(ldm_primary_rd_addr_1),
        .primary_rd_data_0(primary_rd_data_0), .primary_rd_data_1(primary_rd_data_1),
        .secondary_rd_group(secondary_rd_group), .secondary_rd_addr(secondary_rd_addr),
        .secondary_rd_data(secondary_rd_data), .wr_group(busy ? writeback_wr_group : 2'd0),
        .wr_en(ldm_wr_en), .wr_addr(ldm_wr_addr), .wr_data(ldm_wr_data)
    );
    LDM_Readback_v3 readback (
        .CLK(CLK), .RST(RST),
        .allow_start(result_available && !busy && !input_ready),
        .clear_done(safe_input_load_start || run_start),
        .read_start(readback_start),
        .read_start_ready(readback_start_ready),
        .read_valid(readback_valid), .data_ready(readback_ready),
        .read_data(readback_data), .read_index(readback_index),
        .read_done(readback_done), .active(readback_active),
        .ldm_read_addr(readback_ldm_addr),
        .ldm_row_data(primary_rd_data_0)
    );
    OperandAlign_v3 operand_align (
        .feature_valid(feature_valid), .issue_valid(issue_valid),
        .issue_alu_op(issue_alu_op), .issue_s2_valid(issue_s2_valid),
        .issue_relu_en(issue_relu_en), .feature_data_0(feature_data_0),
        .feature_data_1(feature_data_1), .feature_data_2(feature_data_2),
        .weight_data(weight_read_data), .bias_data(bias_read_data),
        .operand_valid(operand_valid), .operand_alu_op(operand_alu_op),
        .operand_s2_valid(operand_s2_valid), .operand_relu_en(operand_relu_en),
        .operand_s0(operand_s0), .operand_s1(operand_s1), .operand_s2(operand_s2)
    );
    ALU_Array_v3 alu_array (
        .CLK(CLK), .RST(RST), .operand_valid(operand_valid),
        .operand_alu_op(operand_alu_op), .operand_s2_valid(operand_s2_valid),
        .operand_relu_en(operand_relu_en), .operand_s0(operand_s0),
        .operand_s1(operand_s1), .operand_s2(operand_s2),
        .meta_block_last(issue_block_last), .meta_context_last(issue_context_last),
        .meta_dest_group(issue_dest_group), .meta_write_addr(issue_write_addr),
        .result_data(alu_result_data), .result_valid(alu_result_valid),
        .result_block_last(alu_result_block_last),
        .result_context_last(alu_result_context_last),
        .result_dest_group(alu_result_dest_group),
        .result_write_addr(alu_result_write_addr)
    );
    WriteBackEngine_v3 writeback (
        .CLK(CLK), .RST(RST), .result_valid(alu_result_valid),
        .result_block_last(alu_result_block_last),
        .result_context_last(alu_result_context_last),
        .result_dest_group(alu_result_dest_group),
        .result_write_addr(alu_result_write_addr), .result_data(alu_result_data),
        .wr_group(writeback_wr_group), .wr_en(writeback_wr_en),
        .wr_addr(writeback_wr_addr), .wr_data(writeback_wr_data),
        .write_commit(writeback_commit),
        .context_commit_done(context_commit_done)
    );
endmodule
