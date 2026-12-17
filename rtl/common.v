`ifndef COMMON_VH
`define COMMON_VH


// ---- General ----
`define WORD_BITS		   16
// All feature-map, Weight and Bias words are already encoded as signed Q6
// before entering the PL core.  RTL stores and processes these 16-bit words;
// it does not perform floating-point conversion or input quantization.
`define FRAC_BITS          6
//`define WEIGHT_BITS      16   // độ rộng trọng số (bits)
//`define BIAS_BITS        16   // độ rộng bias (bits)
//`define LDM_BITS         16   // độ rộng dữ liệu LDM (bits)

`define CRAM_ADDR_BITS   6   // địa chỉ → 2^6 = 64 entries ≥ 42 entries
`define WEIGHT_ADDR_BITS 13   // địa chỉ → 2^13 = 8192 ≥ 6096 entries
`define BIAS_ADDR_BITS    8   // địa chỉ → 2^8 = 256 ≥ 196 entries
`define LDM_ADDR_BITS     6   // địa chỉ mỗi LDM → 2^6 = 64 entries
//Nạp CRAM, Weight RAM, Bias RAM qua AXI, đọc bởi Controller

`define LDM_COUNT        20   // Gồm 4 nhóm LDMx (x=0,1,2,3), mỗi nhóm gồm 20 bộ nhỏ LDM0~LDM19.
`define LDM_GROUP_COUNT   4   // Four ping-pong/source/destination LDM groups.
`define LDM_GROUP_BITS    2   // Selects LDM group 0, 1, 2, or 3.

// ---- CRAM : Context Instruction RAM ----
// Lưu tập mã lệnh ngữ cảnh; nạp qua AXI, đọc bởi Controller
`define CTX_BITS        32   // độ rộng mã lệnh ngữ cảnh (bits)
`define PAD_BITS      		2	// padding bits
`define N_BITS      		5	// number of output channels bits
`define Y_BITS      		3	// iterations per output channel bits, 
`define K_BITS      		5	// number of input channels bits
`define J_BITS      		3	// kernel size bits
//`define ALU_CFG_BITS   	3	// ALU operation config bits
`define STRIDE_BITS      	1	// stride bits, 0: stride=1, 1: stride=2
`define S_LDM_BITS     		2	// source LDM bits. always start at 0
`define D_LDM_BITS     		2	// destination LDM bits
`define SA_LDM_BITS     	6	// starting address bits (for destination LDM), only use for EXE_ADD.

// Context instruction bit fields, packed from MSB to LSB.
`define PAD_MSB             31
`define PAD_LSB             30
`define N_MSB               29
`define N_LSB               25
`define Y_MSB               24
`define Y_LSB               22
`define K_MSB               21
`define K_LSB               17
`define J_MSB               16
`define J_LSB               14
`define ALU_CFG_MSB         13
`define ALU_CFG_LSB         11
`define STRIDE_BIT          10
`define S_LDM_MSB            9
`define S_LDM_LSB            8
`define D_LDM_MSB            7
`define D_LDM_LSB            6
`define SA_LDM_MSB           5
`define SA_LDM_LSB           0


///------ Arithmetic Logic Unit (ALU)------///
	`define ALU_CFG_BITS   	   	3	// ALU operation config bits
	`define EXE_NOP            2'd0
	`define EXE_MAC	           2'd1
	`define EXE_ADD            2'd2
	`define EXE_MP	           2'd3
	//`define EXE_MAC+RELU	   2'd5 ; bit thứ 2.


`endif
