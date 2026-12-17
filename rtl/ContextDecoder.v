`timescale 1ns/1ps
`include "common.v"

module ContextDecoder (
    input  wire [`CTX_BITS-1:0]       context_in,

    output wire [`PAD_BITS-1:0]       pad_out,
    output wire [`N_BITS-1:0]         n_out,
    output wire [`Y_BITS-1:0]         y_out,
    output wire [`K_BITS-1:0]         k_out,
    output wire [`J_BITS-1:0]         j_out,
    output wire [`ALU_CFG_BITS-1:0]   alu_cfg_out,
    output wire [`ALU_CFG_BITS-2:0]   alu_op_out,
    output wire                       relu_en_out,
    output wire                       stride_out,
    output wire [`S_LDM_BITS-1:0]     s_ldm_out,
    output wire [`D_LDM_BITS-1:0]     d_ldm_out,
    output wire [`SA_LDM_BITS-1:0]    sa_ldm_out
);

    assign pad_out     = context_in[`PAD_MSB:`PAD_LSB];
    assign n_out       = context_in[`N_MSB:`N_LSB];
    assign y_out       = context_in[`Y_MSB:`Y_LSB];
    assign k_out       = context_in[`K_MSB:`K_LSB];
    assign j_out       = context_in[`J_MSB:`J_LSB];
    assign alu_cfg_out = context_in[`ALU_CFG_MSB:`ALU_CFG_LSB];
    assign alu_op_out  = alu_cfg_out[1:0];
    assign relu_en_out = alu_cfg_out[2];
    assign stride_out  = context_in[`STRIDE_BIT];
    assign s_ldm_out   = context_in[`S_LDM_MSB:`S_LDM_LSB];
    assign d_ldm_out   = context_in[`D_LDM_MSB:`D_LDM_LSB];
    assign sa_ldm_out  = context_in[`SA_LDM_MSB:`SA_LDM_LSB];

endmodule
