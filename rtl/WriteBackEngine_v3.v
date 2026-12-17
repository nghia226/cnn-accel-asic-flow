`timescale 1ns/1ps
`include "common.v"

// Converts one completed 20-lane ALU result packet into one parallel LDM row
// write.  result_block_last is checked defensively even though the current ALU
// produces result_valid only for completed MAC/ADD/MaxPool blocks.
//
// Verilog-2001 ports: the 20 lanes are packed into one vector, lane i in
// bits [i*WORD_BITS +: WORD_BITS] (addresses: [i*LDM_ADDR_BITS +: LDM_ADDR_BITS]).
module WriteBackEngine_v3 (
    input  wire                                      CLK,
    input  wire                                      RST,

    input  wire                                      result_valid,
    input  wire                                      result_block_last,
    input  wire                                      result_context_last,
    input  wire [`LDM_GROUP_BITS-1:0]                result_dest_group,
    input  wire [`LDM_ADDR_BITS-1:0]                 result_write_addr,
    input  wire [`LDM_COUNT*`WORD_BITS-1:0]          result_data,

    // To LDM_System_v3 synchronous write interface.
    output reg  [`LDM_GROUP_BITS-1:0]                wr_group,
    output reg  [`LDM_COUNT-1:0]                     wr_en,
    output wire [`LDM_COUNT*`LDM_ADDR_BITS-1:0]      wr_addr,
    output wire [`LDM_COUNT*`WORD_BITS-1:0]          wr_data,

    // Registered completion pulses. write_commit is useful for verification
    // and future accounting; context_commit_done releases Controller ST_DRAIN.
    output reg                                       write_commit,
    output reg                                       context_commit_done
);

    wire write_fire;
    wire signed [`WORD_BITS-1:0] result_data_lane [0:`LDM_COUNT-1];
    reg  [`LDM_ADDR_BITS-1:0] wr_addr_lane [0:`LDM_COUNT-1];
    reg  [`WORD_BITS-1:0] wr_data_lane [0:`LDM_COUNT-1];

    genvar flat_lane;
    generate
        for (flat_lane = 0; flat_lane < `LDM_COUNT;
             flat_lane = flat_lane + 1) begin : gen_flat
            assign result_data_lane[flat_lane] =
                result_data[flat_lane*`WORD_BITS +: `WORD_BITS];
            assign wr_addr[flat_lane*`LDM_ADDR_BITS +: `LDM_ADDR_BITS] =
                wr_addr_lane[flat_lane];
            assign wr_data[flat_lane*`WORD_BITS +: `WORD_BITS] =
                wr_data_lane[flat_lane];
        end
    endgenerate

    assign write_fire = result_valid && result_block_last;

    integer lane_index;
    always @(*) begin
        wr_group = result_dest_group;
        wr_en = write_fire ? {`LDM_COUNT{1'b1}} :
                             {`LDM_COUNT{1'b0}};
        for (lane_index = 0; lane_index < `LDM_COUNT;
             lane_index = lane_index + 1) begin
            wr_addr_lane[lane_index] = result_write_addr;
            wr_data_lane[lane_index] = result_data_lane[lane_index];
        end
    end

    // These registers update on the same edge on which LDM consumes wr_en,
    // wr_addr and wr_data.  Controller observes context_commit_done on the next
    // edge, so it cannot leave ST_DRAIN before the final row has been written.
    always @(posedge CLK or negedge RST) begin
        if (~RST) begin
            write_commit        <= 1'b0;
            context_commit_done <= 1'b0;
        end
        else begin
            write_commit        <= write_fire;
            context_commit_done <= write_fire && result_context_last;
        end
    end

endmodule
