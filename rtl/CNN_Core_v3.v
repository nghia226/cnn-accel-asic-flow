`timescale 1ns/1ps
`include "common.v"

// PL-only 1D-CNN core boundary prepared for a future AXI-Lite wrapper.
// Transport and address decoding are intentionally outside this module.
module CNN_Core_v3 (
    input  wire                              CLK,
    input  wire                              RST,

    // Continuous model image: Context -> Weight -> Bias.
    input  wire                              param_load_start,
    output wire                              param_load_start_ready,
    input  wire                              param_valid,
    input  wire [`CTX_BITS-1:0]              param_data,
    output wire                              param_ready,
    output wire                              param_load_done,

    // One 320x1 pre-quantized signed-Q6 signal per inference. The bit pattern
    // is forwarded unchanged to LDM0; no real/float input exists in this core.
    input  wire                              signal_load_start,
    output wire                              signal_load_start_ready,
    input  wire                              signal_valid,
    input  wire signed [`WORD_BITS-1:0]      signal_data,
    output wire                              signal_ready,
    output wire                              signal_load_done,

    input  wire                              start,
    output wire                              start_ready,
    output wire                              busy,
    output wire                              done,

    // 1280-word Group-0 output stream. The consumer advances it with ready.
    input  wire                              readback_start,
    output wire                              readback_start_ready,
    output wire                              readback_valid,
    input  wire                              readback_ready,
    output wire signed [`WORD_BITS-1:0]      readback_data,
    output wire [10:0]                       readback_index,
    output wire                              readback_done
);

    wire context_load_en, context_load_we;
    wire [`CRAM_ADDR_BITS-1:0] context_load_addr;
    wire [`CTX_BITS-1:0] context_load_data;
    wire weight_load_en, weight_load_we;
    wire [`WEIGHT_ADDR_BITS-1:0] weight_load_addr;
    wire [`WORD_BITS-1:0] weight_load_data;
    wire bias_load_en, bias_load_we;
    wire [`BIAS_ADDR_BITS-1:0] bias_load_addr;
    wire [`WORD_BITS-1:0] bias_load_data;

    wire loader_start_ready;
    wire loader_start = param_load_start && param_load_start_ready;
    wire datapath_start_ready;
    wire datapath_input_ready;
    wire gated_signal_load_start;
    wire gated_start;

    assign param_load_start_ready = loader_start_ready && !busy &&
                                    !datapath_input_ready &&
                                    !readback_valid;

    // A completed readback releases Group 0 for the next input load. Before
    // the first inference, readback_start_ready is naturally low.
    assign signal_load_start_ready = param_load_done && !busy &&
                                     !datapath_input_ready &&
                                     !readback_valid &&
                                     (!readback_start_ready || readback_done);
    assign gated_signal_load_start = signal_load_start &&
                                     signal_load_start_ready;
    assign signal_ready = datapath_input_ready;

    assign start_ready = param_load_done && datapath_start_ready;
    assign gated_start = start && start_ready;

    ParameterLoader_v3 parameter_loader (
        .CLK(CLK), .RST(RST),
        .load_start(loader_start), .load_start_ready(loader_start_ready),
        .load_valid(param_valid), .load_data(param_data),
        .load_ready(param_ready), .load_done(param_load_done),
        .context_load_en(context_load_en),
        .context_load_we(context_load_we),
        .context_load_addr(context_load_addr),
        .context_load_data(context_load_data),
        .weight_load_en(weight_load_en), .weight_load_we(weight_load_we),
        .weight_load_addr(weight_load_addr), .weight_load_data(weight_load_data),
        .bias_load_en(bias_load_en), .bias_load_we(bias_load_we),
        .bias_load_addr(bias_load_addr), .bias_load_data(bias_load_data)
    );

    Datapath_v3 datapath (
        .CLK(CLK), .RST(RST),
        .context_load_en(context_load_en), .context_load_we(context_load_we),
        .context_load_addr(context_load_addr), .context_load_data(context_load_data),
        .weight_load_en(weight_load_en), .weight_load_we(weight_load_we),
        .weight_load_addr(weight_load_addr), .weight_load_data(weight_load_data),
        .bias_load_en(bias_load_en), .bias_load_we(bias_load_we),
        .bias_load_addr(bias_load_addr), .bias_load_data(bias_load_data),
        .input_load_start(gated_signal_load_start),
        .input_valid(signal_valid), .input_data(signal_data),
        .input_ready(datapath_input_ready), .input_load_done(signal_load_done),
        .start(gated_start), .start_ready(datapath_start_ready),
        .busy(busy), .done(done),
        .readback_start(readback_start),
        .readback_start_ready(readback_start_ready),
        .readback_valid(readback_valid), .readback_ready(readback_ready),
        .readback_data(readback_data), .readback_index(readback_index),
        .readback_done(readback_done)
    );

endmodule
