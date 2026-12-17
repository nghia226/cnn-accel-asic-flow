`timescale 1ns/1ps
`include "common.v"

// Sequential-row feature reader with a shared 45-word sliding register window.
//
// Request order remains n -> y -> k -> j.  For MAC, twenty ALU lanes represent
// twenty spatial output points of the same n/y block.  The window shifts by
// one sample for every accepted j>0 request; stride only changes the fixed
// output slicing (window[i] or window[2*i]).
//
// Prefix values for the next (k,y) request are prefetched while the current
// j=1 tap executes.  A tag protects the staged prefix.  If a request arrives
// after reset or out of sequence, req_ready is held low for one recovery cycle
// while the correct prefix row is read.  The controller must hold all request
// fields stable until req_valid && req_ready.
module FeatureReadEngine_v3 (
    input  wire                                      CLK,
    input  wire                                      RST,

    input  wire                                      req_valid,
    output reg                                       req_ready,
    input  wire [`ALU_CFG_BITS-2:0]                  alu_op,
    input  wire [`LDM_GROUP_BITS-1:0]                source_group,
    input  wire [`N_BITS-1:0]                        n_index,
    input  wire [`Y_BITS-1:0]                        y_index,
    input  wire [`Y_BITS-1:0]                        y_max,
    input  wire [`K_BITS-1:0]                        k_index,
    input  wire [`K_BITS-1:0]                        k_max,
    input  wire [`J_BITS-1:0]                        j_index,
    input  wire [`J_BITS-1:0]                        j_max,
    input  wire [`PAD_BITS-1:0]                      pad_left,
    input  wire                                      stride,

    // Common-row read interface to LDM_System_v3.
    output wire [`LDM_GROUP_BITS-1:0]                primary_rd_group,
    output reg  [`LDM_ADDR_BITS-1:0]                 primary_rd_addr_0,
    output reg  [`LDM_ADDR_BITS-1:0]                 primary_rd_addr_1,
    input  wire [`LDM_COUNT*`WORD_BITS-1:0]          primary_rd_data_0,
    input  wire [`LDM_COUNT*`WORD_BITS-1:0]          primary_rd_data_1,

    output wire [`LDM_GROUP_BITS-1:0]                secondary_rd_group,
    output reg  [`LDM_ADDR_BITS-1:0]                 secondary_rd_addr,
    input  wire [`LDM_COUNT*`WORD_BITS-1:0]          secondary_rd_data,

    output wire [`LDM_COUNT*`WORD_BITS-1:0]          feature_data_0,
    output wire [`LDM_COUNT*`WORD_BITS-1:0]          feature_data_1,
    output wire [`LDM_COUNT*`WORD_BITS-1:0]          feature_data_2,
    output reg                                       feature_valid
);

    // Verilog-2001: unpack packed lane vectors into local lane arrays.
    wire signed [`WORD_BITS-1:0] primary_rd_data_0_lane [0:`LDM_COUNT-1];
    wire signed [`WORD_BITS-1:0] primary_rd_data_1_lane [0:`LDM_COUNT-1];
    wire signed [`WORD_BITS-1:0] secondary_rd_data_lane [0:`LDM_COUNT-1];
    reg  signed [`WORD_BITS-1:0] feature_data_0_lane [0:`LDM_COUNT-1];
    reg  signed [`WORD_BITS-1:0] feature_data_1_lane [0:`LDM_COUNT-1];
    reg  signed [`WORD_BITS-1:0] feature_data_2_lane [0:`LDM_COUNT-1];

    genvar flat_lane;
    generate
        for (flat_lane = 0; flat_lane < `LDM_COUNT;
             flat_lane = flat_lane + 1) begin : gen_flat
            assign primary_rd_data_0_lane[flat_lane] =
                primary_rd_data_0[flat_lane*`WORD_BITS +: `WORD_BITS];
            assign primary_rd_data_1_lane[flat_lane] =
                primary_rd_data_1[flat_lane*`WORD_BITS +: `WORD_BITS];
            assign secondary_rd_data_lane[flat_lane] =
                secondary_rd_data[flat_lane*`WORD_BITS +: `WORD_BITS];
            assign feature_data_0[flat_lane*`WORD_BITS +: `WORD_BITS] =
                feature_data_0_lane[flat_lane];
            assign feature_data_1[flat_lane*`WORD_BITS +: `WORD_BITS] =
                feature_data_1_lane[flat_lane];
            assign feature_data_2[flat_lane*`WORD_BITS +: `WORD_BITS] =
                feature_data_2_lane[flat_lane];
        end
    endgenerate

    localparam integer WINDOW_SIZE = 45;
    localparam integer PREFIX_SIZE = 3;
    localparam [`LDM_GROUP_BITS-1:0] RESIDUAL_GROUP = 2'd3;

    reg signed [`WORD_BITS-1:0] window_reg [0:WINDOW_SIZE-1];
    reg signed [`WORD_BITS-1:0] prefix_stage [0:PREFIX_SIZE-1];
    reg prefix_valid;
    reg [`ALU_CFG_BITS-2:0] prefix_op;
    reg [`LDM_GROUP_BITS-1:0] prefix_group;
    reg [`N_BITS-1:0] prefix_channel;
    reg [`Y_BITS-1:0] prefix_y;
    reg [`PAD_BITS-1:0] prefix_pad;
    reg prefix_stride;
    reg [4:0] prefix_blocks;

    reg [`ALU_CFG_BITS-2:0] window_op;
    reg window_stride;

    reg [4:0] source_blocks;
    reg [4:0] row_base;
    reg [`N_BITS-1:0] active_channel;
    reg [`LDM_ADDR_BITS-1:0] channel_base;
    reg config_supported;
    reg operation_supported;

    reg [`K_BITS-1:0] next_k;
    reg [`Y_BITS-1:0] next_y;
    reg [`N_BITS-1:0] next_channel;
    reg [4:0] next_row_base;
    reg [`LDM_ADDR_BITS-1:0] next_channel_base;

    reg main_row_0_valid;
    reg main_row_1_valid;
    reg suffix_row_valid;
    reg current_prefix_required;
    reg current_prefix_matches;
    reg request_needs_prefix;
    reg needs_recovery;
    reg next_prefix_required;
    reg [3:0] suffix_count;

    reg [`LDM_ADDR_BITS-1:0] main_addr_0;
    reg [`LDM_ADDR_BITS-1:0] main_addr_1;
    reg [`LDM_ADDR_BITS-1:0] current_prefix_addr;
    reg [`LDM_ADDR_BITS-1:0] current_suffix_addr;
    reg [`LDM_ADDR_BITS-1:0] next_prefix_addr;

    integer slot_index;
    integer lane_index;
    integer comb_lane_index;
    integer prefix_index;
    integer suffix_index;

    assign primary_rd_group   = source_group;
    assign secondary_rd_group = RESIDUAL_GROUP;

    // Configuration, row addresses, next-request prediction and handshake.
    always @(*) begin
        source_blocks       = {2'b00, y_max} + 5'd1;
        row_base            = {2'b00, y_index};
        active_channel      = n_index;
        operation_supported = 1'b1;

        case (alu_op)
            `EXE_MAC: begin
                active_channel = k_index;
                if (stride) begin
                    source_blocks = source_blocks << 1;
                    row_base      = row_base << 1;
                end
            end
            `EXE_MP:  active_channel = n_index;
            `EXE_ADD: active_channel = n_index;
            default: operation_supported = 1'b0;
        endcase

        channel_base     = {`LDM_ADDR_BITS{1'b0}};
        config_supported = 1'b1;
        case (source_blocks)
            5'd1:  channel_base = {1'b0, active_channel};
            5'd2:  channel_base = {1'b0, active_channel} << 1;
            5'd4:  channel_base = {1'b0, active_channel} << 2;
            5'd8:  channel_base = {1'b0, active_channel} << 3;
            5'd16: channel_base = {1'b0, active_channel} << 4;
            default: begin
                channel_base     = {`LDM_ADDR_BITS{1'b0}};
                config_supported = 1'b0;
            end
        endcase

        main_row_0_valid = (row_base < source_blocks);
        main_row_1_valid = ((row_base + 5'd1) < source_blocks);
        suffix_row_valid = stride &&
                           ((row_base + 5'd2) < source_blocks);

        main_addr_0 = main_row_0_valid ?
            channel_base + row_base : {`LDM_ADDR_BITS{1'b0}};
        main_addr_1 = main_row_1_valid ?
            channel_base + row_base + 5'd1 : {`LDM_ADDR_BITS{1'b0}};
        current_prefix_addr = (row_base != 0) ?
            channel_base + row_base - 5'd1 : {`LDM_ADDR_BITS{1'b0}};
        current_suffix_addr = suffix_row_valid ?
            channel_base + row_base + 5'd2 : {`LDM_ADDR_BITS{1'b0}};

        current_prefix_required = (pad_left != 0) && (row_base != 0) &&
            ((alu_op == `EXE_MAC) || (alu_op == `EXE_MP));
        current_prefix_matches = prefix_valid &&
            (prefix_op      == alu_op) &&
            (prefix_group   == source_group) &&
            (prefix_channel == active_channel) &&
            (prefix_y       == y_index) &&
            (prefix_pad     == pad_left) &&
            (prefix_stride  == stride) &&
            (prefix_blocks  == source_blocks);

        request_needs_prefix = current_prefix_required &&
            (((alu_op == `EXE_MAC) && (j_index == 0)) ||
             (alu_op == `EXE_MP));
        needs_recovery = request_needs_prefix &&
                         !current_prefix_matches;

        // Context fields store maxima.  The next feature request follows the
        // fixed n->y->k->j loop; n does not change the source feature address.
        if (k_index < k_max) begin
            next_k = k_index + 1'b1;
            next_y = y_index;
        end
        else begin
            next_k = {`K_BITS{1'b0}};
            if (y_index < y_max)
                next_y = y_index + 1'b1;
            else
                next_y = {`Y_BITS{1'b0}};
        end
        next_channel = next_k;
        next_row_base = {2'b00, next_y};
        if (stride)
            next_row_base = next_row_base << 1;

        next_channel_base = {`LDM_ADDR_BITS{1'b0}};
        case (source_blocks)
            5'd1:  next_channel_base = {1'b0, next_channel};
            5'd2:  next_channel_base = {1'b0, next_channel} << 1;
            5'd4:  next_channel_base = {1'b0, next_channel} << 2;
            5'd8:  next_channel_base = {1'b0, next_channel} << 3;
            5'd16: next_channel_base = {1'b0, next_channel} << 4;
            default: next_channel_base = {`LDM_ADDR_BITS{1'b0}};
        endcase
        next_prefix_required = (pad_left != 0) && (next_row_base != 0);
        next_prefix_addr = next_prefix_required ?
            next_channel_base + next_row_base - 5'd1 :
            {`LDM_ADDR_BITS{1'b0}};

        // Number of real samples after the 20/40 main values.  j_max is used
        // explicitly so the implementation is not tied to one pad/kernel rule.
        suffix_count = 0;
        if (alu_op == `EXE_MAC) begin
            if (stride) begin
                if ({1'b0, j_max} > ({2'b00, pad_left} + 1'b1))
                    suffix_count = {1'b0, j_max} -
                                   {2'b00, pad_left} - 1'b1;
            end
            else if ({1'b0, j_max} > {2'b00, pad_left})
                suffix_count = {1'b0, j_max} - {2'b00, pad_left};
        end
        else if (alu_op == `EXE_MP) begin
            suffix_count = 4'd2 - {2'b00, pad_left};
        end

        req_ready = config_supported && operation_supported &&
                    !needs_recovery;

        primary_rd_addr_0 = {`LDM_ADDR_BITS{1'b0}};
        primary_rd_addr_1 = {`LDM_ADDR_BITS{1'b0}};
        secondary_rd_addr = {`LDM_ADDR_BITS{1'b0}};

        if (config_supported && operation_supported) begin
            case (alu_op)
                `EXE_MAC: begin
                    if (j_index == 0) begin
                        if (needs_recovery)
                            primary_rd_addr_0 = current_prefix_addr;
                        else begin
                            primary_rd_addr_0 = main_addr_0;
                            primary_rd_addr_1 = main_addr_1;
                        end
                    end
                    else if (j_index == 1) begin
                        if (stride) begin
                            primary_rd_addr_0 = current_suffix_addr;
                            primary_rd_addr_1 = next_prefix_addr;
                        end
                        else begin
                            primary_rd_addr_0 = next_prefix_addr;
                        end
                    end
                end
                `EXE_MP: begin
                    if (needs_recovery)
                        primary_rd_addr_0 = current_prefix_addr;
                    else begin
                        primary_rd_addr_0 = main_addr_0;
                        primary_rd_addr_1 = main_addr_1;
                    end
                end
                `EXE_ADD: begin
                    primary_rd_addr_0 = main_addr_0;
                    secondary_rd_addr = main_addr_0;
                end
            endcase
        end
    end

    // Window load/shift and prefix staging.
    always @(posedge CLK or negedge RST) begin
        if (~RST) begin
            feature_valid <= 1'b0;
            prefix_valid  <= 1'b0;
            prefix_op     <= `EXE_NOP;
            prefix_group  <= 0;
            prefix_channel <= 0;
            prefix_y      <= 0;
            prefix_pad    <= 0;
            prefix_stride <= 0;
            prefix_blocks <= 0;
            window_op     <= `EXE_NOP;
            window_stride <= 0;
            for (slot_index = 0; slot_index < WINDOW_SIZE;
                 slot_index = slot_index + 1)
                window_reg[slot_index] <= {`WORD_BITS{1'b0}};
            for (prefix_index = 0; prefix_index < PREFIX_SIZE;
                 prefix_index = prefix_index + 1)
                prefix_stage[prefix_index] <= {`WORD_BITS{1'b0}};
        end
        else begin
            feature_valid <= req_valid && req_ready;

            // Recovery consumes no request.  Only the missing prefix and its
            // tag are captured; the controller continues holding j=0.
            if (req_valid && needs_recovery) begin
                for (prefix_index = 0; prefix_index < PREFIX_SIZE;
                     prefix_index = prefix_index + 1) begin
                    if (prefix_index < pad_left)
                        prefix_stage[prefix_index] <= primary_rd_data_0_lane[
                            `LDM_COUNT - pad_left + prefix_index];
                    else
                        prefix_stage[prefix_index] <= {`WORD_BITS{1'b0}};
                end
                prefix_valid   <= 1'b1;
                prefix_op      <= alu_op;
                prefix_group   <= source_group;
                prefix_channel <= active_channel;
                prefix_y       <= y_index;
                prefix_pad     <= pad_left;
                prefix_stride  <= stride;
                prefix_blocks  <= source_blocks;
            end
            else if (req_valid && req_ready) begin
                window_op     <= alu_op;
                window_stride <= stride;

                case (alu_op)
                    `EXE_MAC: begin
                        if (j_index == 0) begin
                            for (slot_index = 0; slot_index < WINDOW_SIZE;
                                 slot_index = slot_index + 1)
                                window_reg[slot_index] <=
                                    {`WORD_BITS{1'b0}};

                            for (prefix_index = 0;
                                 prefix_index < PREFIX_SIZE;
                                 prefix_index = prefix_index + 1) begin
                                if (prefix_index < pad_left) begin
                                    if (current_prefix_required)
                                        window_reg[prefix_index] <=
                                            prefix_stage[prefix_index];
                                    else
                                        window_reg[prefix_index] <=
                                            {`WORD_BITS{1'b0}};
                                end
                            end

                            for (lane_index = 0; lane_index < `LDM_COUNT;
                                 lane_index = lane_index + 1) begin
                                if (main_row_0_valid)
                                    window_reg[pad_left + lane_index] <=
                                        primary_rd_data_0_lane[lane_index];
                                if (stride && main_row_1_valid)
                                    window_reg[pad_left + `LDM_COUNT +
                                               lane_index] <=
                                        primary_rd_data_1_lane[lane_index];
                            end

                            // Stride-1 needs at most three samples from the
                            // following row; port 1 obtains them during j=0.
                            if (!stride && main_row_1_valid) begin
                                for (suffix_index = 0;
                                     suffix_index < PREFIX_SIZE;
                                     suffix_index = suffix_index + 1) begin
                                    if (suffix_index < suffix_count)
                                        window_reg[pad_left + `LDM_COUNT +
                                                   suffix_index] <=
                                            primary_rd_data_1_lane[suffix_index];
                                end
                            end
                        end
                        else begin
                            // Kernel tap always advances by one input sample.
                            for (slot_index = 0;
                                 slot_index < WINDOW_SIZE-1;
                                 slot_index = slot_index + 1)
                                window_reg[slot_index] <=
                                    window_reg[slot_index+1];
                            window_reg[WINDOW_SIZE-1] <=
                                {`WORD_BITS{1'b0}};

                            if (j_index == 1) begin
                                // Stride-2 suffix is read after j=0 because
                                // both read ports were occupied by the 40-word
                                // main window.  Values are inserted at their
                                // post-shift positions.
                                if (stride && suffix_row_valid) begin
                                    for (suffix_index = 0;
                                         suffix_index < PREFIX_SIZE;
                                         suffix_index = suffix_index + 1) begin
                                        if (suffix_index < suffix_count)
                                            window_reg[pad_left + 39 +
                                                       suffix_index] <=
                                                primary_rd_data_0_lane[
                                                    suffix_index];
                                    end
                                end

                                // Port 1 (stride 2) or port 0 (stride 1)
                                // concurrently stages the next request prefix.
                                if (next_prefix_required) begin
                                    for (prefix_index = 0;
                                         prefix_index < PREFIX_SIZE;
                                         prefix_index = prefix_index + 1) begin
                                        if (prefix_index < pad_left) begin
                                            if (stride)
                                                prefix_stage[prefix_index] <=
                                                    primary_rd_data_1_lane[
                                                        `LDM_COUNT-pad_left+
                                                        prefix_index];
                                            else
                                                prefix_stage[prefix_index] <=
                                                    primary_rd_data_0_lane[
                                                        `LDM_COUNT-pad_left+
                                                        prefix_index];
                                        end
                                        else
                                            prefix_stage[prefix_index] <=
                                                {`WORD_BITS{1'b0}};
                                    end
                                    prefix_valid   <= 1'b1;
                                    prefix_op      <= `EXE_MAC;
                                    prefix_group   <= source_group;
                                    prefix_channel <= next_channel;
                                    prefix_y       <= next_y;
                                    prefix_pad     <= pad_left;
                                    prefix_stride  <= stride;
                                    prefix_blocks  <= source_blocks;
                                end
                                else begin
                                    prefix_valid <= 1'b0;
                                end
                            end
                        end
                    end

                    `EXE_MP: begin
                        for (slot_index = 0; slot_index < WINDOW_SIZE;
                             slot_index = slot_index + 1)
                            window_reg[slot_index] <= {`WORD_BITS{1'b0}};

                        for (prefix_index = 0; prefix_index < PREFIX_SIZE;
                             prefix_index = prefix_index + 1) begin
                            if (prefix_index < pad_left) begin
                                if (current_prefix_required)
                                    window_reg[prefix_index] <=
                                        prefix_stage[prefix_index];
                                else
                                    window_reg[prefix_index] <=
                                        {`WORD_BITS{1'b0}};
                            end
                        end
                        for (lane_index = 0; lane_index < `LDM_COUNT;
                             lane_index = lane_index + 1) begin
                            if (main_row_0_valid)
                                window_reg[pad_left + lane_index] <=
                                    primary_rd_data_0_lane[lane_index];
                        end
                        if (main_row_1_valid) begin
                            for (suffix_index = 0;
                                 suffix_index < PREFIX_SIZE;
                                 suffix_index = suffix_index + 1) begin
                                if (suffix_index < suffix_count)
                                    window_reg[pad_left + `LDM_COUNT +
                                               suffix_index] <=
                                        primary_rd_data_1_lane[suffix_index];
                            end
                        end

                        // MaxPool advances y inside n.  The end of the current
                        // row is exactly the prefix of the next y block.
                        if ((pad_left != 0) && (y_index < y_max)) begin
                            for (prefix_index = 0;
                                 prefix_index < PREFIX_SIZE;
                                 prefix_index = prefix_index + 1) begin
                                if (prefix_index < pad_left)
                                    prefix_stage[prefix_index] <=
                                        primary_rd_data_0_lane[
                                            `LDM_COUNT-pad_left+prefix_index];
                                else
                                    prefix_stage[prefix_index] <=
                                        {`WORD_BITS{1'b0}};
                            end
                            prefix_valid   <= 1'b1;
                            prefix_op      <= `EXE_MP;
                            prefix_group   <= source_group;
                            prefix_channel <= n_index;
                            prefix_y       <= y_index + 1'b1;
                            prefix_pad     <= pad_left;
                            prefix_stride  <= 1'b0;
                            prefix_blocks  <= source_blocks;
                        end
                        else begin
                            prefix_valid <= 1'b0;
                        end
                    end

                    `EXE_ADD: begin
                        for (slot_index = 0; slot_index < WINDOW_SIZE;
                             slot_index = slot_index + 1)
                            window_reg[slot_index] <= {`WORD_BITS{1'b0}};
                        for (lane_index = 0; lane_index < `LDM_COUNT;
                             lane_index = lane_index + 1) begin
                            window_reg[lane_index] <=
                                primary_rd_data_0_lane[lane_index];
                            window_reg[`LDM_COUNT + lane_index] <=
                                secondary_rd_data_lane[lane_index];
                        end
                        prefix_valid <= 1'b0;
                    end
                endcase
            end
        end
    end

    // Registered window is the response pipeline boundary.  Slicing is fixed
    // and small: stride-2 MAC selects even positions; every j shifts the data.
    always @(*) begin
        for (comb_lane_index = 0; comb_lane_index < `LDM_COUNT;
             comb_lane_index = comb_lane_index + 1) begin
            feature_data_0_lane[comb_lane_index] = {`WORD_BITS{1'b0}};
            feature_data_1_lane[comb_lane_index] = {`WORD_BITS{1'b0}};
            feature_data_2_lane[comb_lane_index] = {`WORD_BITS{1'b0}};
            case (window_op)
                `EXE_MAC: begin
                    if (window_stride)
                        feature_data_0_lane[comb_lane_index] =
                            window_reg[comb_lane_index << 1];
                    else
                        feature_data_0_lane[comb_lane_index] = window_reg[comb_lane_index];
                end
                `EXE_MP: begin
                    feature_data_0_lane[comb_lane_index] = window_reg[comb_lane_index];
                    feature_data_1_lane[comb_lane_index] = window_reg[comb_lane_index+1];
                    feature_data_2_lane[comb_lane_index] = window_reg[comb_lane_index+2];
                end
                `EXE_ADD: begin
                    feature_data_0_lane[comb_lane_index] = window_reg[comb_lane_index];
                    feature_data_2_lane[comb_lane_index] =
                        window_reg[`LDM_COUNT + comb_lane_index];
                end
            endcase
        end
    end

endmodule
