`timescale 1ns/1ps
`include "common.v"

// Sequential parameter loader for the fixed Mina v3 model image.
// One transaction contains, without mandatory gaps:
//   42 Context words (32-bit), 6096 Weight words (low 16-bit), then
//   196 Bias words (low 16-bit).
// The AXI-Lite wrapper added later only has to generate start/valid/data.
module ParameterLoader_v3 (
    input  wire                              CLK,
    input  wire                              RST,

    input  wire                              load_start,
    output wire                              load_start_ready,
    input  wire                              load_valid,
    input  wire [`CTX_BITS-1:0]              load_data,
    output wire                              load_ready,
    output reg                               load_done,

    output wire                              context_load_en,
    output wire                              context_load_we,
    output wire [`CRAM_ADDR_BITS-1:0]        context_load_addr,
    output wire [`CTX_BITS-1:0]              context_load_data,

    output wire                              weight_load_en,
    output wire                              weight_load_we,
    output wire [`WEIGHT_ADDR_BITS-1:0]      weight_load_addr,
    output wire [`WORD_BITS-1:0]             weight_load_data,

    output wire                              bias_load_en,
    output wire                              bias_load_we,
    output wire [`BIAS_ADDR_BITS-1:0]        bias_load_addr,
    output wire [`WORD_BITS-1:0]             bias_load_data
);

    localparam [1:0] LOAD_CONTEXT = 2'd0;
    localparam [1:0] LOAD_WEIGHT  = 2'd1;
    localparam [1:0] LOAD_BIAS    = 2'd2;

    localparam [`CRAM_ADDR_BITS-1:0]   CONTEXT_LAST = 6'd41;
    localparam [`WEIGHT_ADDR_BITS-1:0] WEIGHT_LAST  = 13'd6095;
    localparam [`BIAS_ADDR_BITS-1:0]   BIAS_LAST    = 8'd195;

    reg                                   loading;
    reg [1:0]                             load_phase;
    reg [`CRAM_ADDR_BITS-1:0]             context_addr_rg;
    reg [`WEIGHT_ADDR_BITS-1:0]           weight_addr_rg;
    reg [`BIAS_ADDR_BITS-1:0]             bias_addr_rg;

    wire load_fire = loading && load_valid;

    assign load_start_ready = !loading;
    assign load_ready       = loading;

    assign context_load_en   = load_fire && (load_phase == LOAD_CONTEXT);
    assign context_load_we   = context_load_en;
    assign context_load_addr = context_addr_rg;
    assign context_load_data = load_data;

    assign weight_load_en   = load_fire && (load_phase == LOAD_WEIGHT);
    assign weight_load_we   = weight_load_en;
    assign weight_load_addr = weight_addr_rg;
    assign weight_load_data = load_data[`WORD_BITS-1:0];

    assign bias_load_en   = load_fire && (load_phase == LOAD_BIAS);
    assign bias_load_we   = bias_load_en;
    assign bias_load_addr = bias_addr_rg;
    assign bias_load_data = load_data[`WORD_BITS-1:0];

    always @(posedge CLK or negedge RST) begin
        if (~RST) begin
            loading         <= 1'b0;
            load_done       <= 1'b0;
            load_phase      <= LOAD_CONTEXT;
            context_addr_rg <= 0;
            weight_addr_rg  <= 0;
            bias_addr_rg    <= 0;
        end
        else begin
            if (load_start && load_start_ready) begin
                loading         <= 1'b1;
                load_done       <= 1'b0;
                load_phase      <= LOAD_CONTEXT;
                context_addr_rg <= 0;
                weight_addr_rg  <= 0;
                bias_addr_rg    <= 0;
            end
            else if (load_fire) begin
                case (load_phase)
                    LOAD_CONTEXT: begin
                        if (context_addr_rg == CONTEXT_LAST) begin
                            load_phase      <= LOAD_WEIGHT;
                            weight_addr_rg  <= 0;
                        end
                        else
                            context_addr_rg <= context_addr_rg + 1'b1;
                    end

                    LOAD_WEIGHT: begin
                        if (weight_addr_rg == WEIGHT_LAST) begin
                            load_phase   <= LOAD_BIAS;
                            bias_addr_rg <= 0;
                        end
                        else
                            weight_addr_rg <= weight_addr_rg + 1'b1;
                    end

                    LOAD_BIAS: begin
                        if (bias_addr_rg == BIAS_LAST) begin
                            loading   <= 1'b0;
                            load_done <= 1'b1;
                        end
                        else
                            bias_addr_rg <= bias_addr_rg + 1'b1;
                    end

                    default: begin
                        loading   <= 1'b0;
                        load_done <= 1'b0;
                    end
                endcase
            end
        end
    end

endmodule
