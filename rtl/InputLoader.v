`timescale 1ns/1ps
`include "common.v"

// Loads one preprocessed 320 x 1 signed-Q6 input tensor into the 20 banks of
// LDM0. Samples are already fixed-point words when presented here: this block
// performs no scaling, rounding or floating-point conversion. They are
// accepted using valid/ready and stored bit-exactly in interleaved order.
//
// Verilog-2001 ports: the 20 lanes are packed into one vector, lane i in
// bits [i*LDM_ADDR_BITS +: LDM_ADDR_BITS] (addresses) and
// [i*WORD_BITS +: WORD_BITS] (data).
module InputLoader (
    input  wire                                  CLK,
    input  wire                                  RST,

    input  wire                                  load_start,
    input  wire                                  input_valid,
    input  wire signed [`WORD_BITS-1:0]          input_data,
    output wire                                  input_ready,
    output reg                                   load_done,

    output reg [`LDM_COUNT-1:0]                  ldm_wr_en,
    output wire [`LDM_COUNT*`LDM_ADDR_BITS-1:0]  ldm_wr_addr,
    output wire [`LDM_COUNT*`WORD_BITS-1:0]      ldm_wr_data
);

    localparam INPUT_LAST_BANK = `LDM_COUNT - 1;
    localparam INPUT_LAST_ADDR = (320 / `LDM_COUNT) - 1;

    reg                                          loading;
    reg [4:0]                                    bank_counter;
    reg [`LDM_ADDR_BITS-1:0]                     addr_counter;

    reg [`LDM_ADDR_BITS-1:0] ldm_wr_addr_lane [0:`LDM_COUNT-1];
    reg [`WORD_BITS-1:0]     ldm_wr_data_lane [0:`LDM_COUNT-1];

    genvar flat_lane;
    generate
        for (flat_lane = 0; flat_lane < `LDM_COUNT;
             flat_lane = flat_lane + 1) begin : gen_flat
            assign ldm_wr_addr[flat_lane*`LDM_ADDR_BITS +: `LDM_ADDR_BITS] =
                ldm_wr_addr_lane[flat_lane];
            assign ldm_wr_data[flat_lane*`WORD_BITS +: `WORD_BITS] =
                ldm_wr_data_lane[flat_lane];
        end
    endgenerate

    integer bank_index;

    assign input_ready = loading;

    always @(*) begin
        ldm_wr_en = {`LDM_COUNT{1'b0}};

        for (bank_index = 0; bank_index < `LDM_COUNT;
             bank_index = bank_index + 1) begin
            ldm_wr_addr_lane[bank_index] = {`LDM_ADDR_BITS{1'b0}};
            ldm_wr_data_lane[bank_index] = {`WORD_BITS{1'b0}};
        end

        if (loading && input_valid) begin
            ldm_wr_en[bank_counter]   = 1'b1;
            ldm_wr_addr_lane[bank_counter] = addr_counter;
            ldm_wr_data_lane[bank_counter] = input_data;
        end
    end

    always @(posedge CLK or negedge RST) begin
        if (~RST) begin
            loading      <= 1'b0;
            load_done    <= 1'b0;
            bank_counter <= 5'd0;
            addr_counter <= {`LDM_ADDR_BITS{1'b0}};
        end
        else begin
            if (load_start) begin
                loading      <= 1'b1;
                load_done    <= 1'b0;
                bank_counter <= 5'd0;
                addr_counter <= {`LDM_ADDR_BITS{1'b0}};
            end
            else if (loading && input_valid) begin
                if ((bank_counter == INPUT_LAST_BANK) &&
                    (addr_counter == INPUT_LAST_ADDR)) begin
                    loading      <= 1'b0;
                    load_done    <= 1'b1;
                    bank_counter <= bank_counter;
                    addr_counter <= addr_counter;
                end
                else if (bank_counter == INPUT_LAST_BANK) begin
                    bank_counter <= 5'd0;
                    addr_counter <= addr_counter + 1'b1;
                end
                else begin
                    bank_counter <= bank_counter + 1'b1;
                    addr_counter <= addr_counter;
                end
            end
        end
    end

endmodule
