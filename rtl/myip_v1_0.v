
`timescale 1 ns / 1 ps
`include "common.v"

// AXI-Lite wrapper for CNN_Core_v3. The AXI and CNN core share one clock and
// the active-low AXI reset is connected directly to the core's active-low RST.

	module myip_v1_0 #
	(
		// Users to add parameters here

		// User parameters ends
		// Do not modify the parameters beyond this line


		// Parameters of Axi Slave Bus Interface S00_AXI
		parameter integer C_S00_AXI_DATA_WIDTH	= 32,
		parameter integer C_S00_AXI_ADDR_WIDTH	= 4
	)
	(
		// Users to add ports here

		// User ports ends
		// Do not modify the ports beyond this line


		// Ports of Axi Slave Bus Interface S00_AXI
		input wire  s00_axi_aclk,
		input wire  s00_axi_aresetn,
		input wire [C_S00_AXI_ADDR_WIDTH-1 : 0] s00_axi_awaddr,
		input wire [2 : 0] s00_axi_awprot,
		input wire  s00_axi_awvalid,
		output wire  s00_axi_awready,
		input wire [C_S00_AXI_DATA_WIDTH-1 : 0] s00_axi_wdata,
		input wire [(C_S00_AXI_DATA_WIDTH/8)-1 : 0] s00_axi_wstrb,
		input wire  s00_axi_wvalid,
		output wire  s00_axi_wready,
		output wire [1 : 0] s00_axi_bresp,
		output wire  s00_axi_bvalid,
		input wire  s00_axi_bready,
		input wire [C_S00_AXI_ADDR_WIDTH-1 : 0] s00_axi_araddr,
		input wire [2 : 0] s00_axi_arprot,
		input wire  s00_axi_arvalid,
		output wire  s00_axi_arready,
		output wire [C_S00_AXI_DATA_WIDTH-1 : 0] s00_axi_rdata,
		output wire [1 : 0] s00_axi_rresp,
		output wire  s00_axi_rvalid,
		input wire  s00_axi_rready
	);

	// CNN core handshake wires driven/observed by the AXI register adapter.
	wire core_param_load_start;
	wire core_param_load_start_ready;
	wire core_param_valid;
	wire [`CTX_BITS-1:0] core_param_data;
	wire core_param_ready;
	wire core_param_load_done;
	wire core_signal_load_start;
	wire core_signal_load_start_ready;
	wire core_signal_valid;
	wire signed [`WORD_BITS-1:0] core_signal_data;
	wire core_signal_ready;
	wire core_signal_load_done;
	wire core_start;
	wire core_start_ready;
	wire core_busy;
	wire core_done;
	wire core_readback_start;
	wire core_readback_start_ready;
	wire core_readback_valid;
	wire core_readback_ready;
	wire signed [`WORD_BITS-1:0] core_readback_data;
	wire [10:0] core_readback_index;
	wire core_readback_done;

// Instantiation of Axi Bus Interface S00_AXI
	myip_v1_0_S00_AXI # ( 
		.C_S_AXI_DATA_WIDTH(C_S00_AXI_DATA_WIDTH),
		.C_S_AXI_ADDR_WIDTH(C_S00_AXI_ADDR_WIDTH)
	) myip_v1_0_S00_AXI_inst (
		.S_AXI_ACLK(s00_axi_aclk),
		.S_AXI_ARESETN(s00_axi_aresetn),
		.S_AXI_AWADDR(s00_axi_awaddr),
		.S_AXI_AWPROT(s00_axi_awprot),
		.S_AXI_AWVALID(s00_axi_awvalid),
		.S_AXI_AWREADY(s00_axi_awready),
		.S_AXI_WDATA(s00_axi_wdata),
		.S_AXI_WSTRB(s00_axi_wstrb),
		.S_AXI_WVALID(s00_axi_wvalid),
		.S_AXI_WREADY(s00_axi_wready),
		.S_AXI_BRESP(s00_axi_bresp),
		.S_AXI_BVALID(s00_axi_bvalid),
		.S_AXI_BREADY(s00_axi_bready),
		.S_AXI_ARADDR(s00_axi_araddr),
		.S_AXI_ARPROT(s00_axi_arprot),
		.S_AXI_ARVALID(s00_axi_arvalid),
		.S_AXI_ARREADY(s00_axi_arready),
		.S_AXI_RDATA(s00_axi_rdata),
		.S_AXI_RRESP(s00_axi_rresp),
		.S_AXI_RVALID(s00_axi_rvalid),
		.S_AXI_RREADY(s00_axi_rready),
		.core_param_load_start(core_param_load_start),
		.core_param_load_start_ready(core_param_load_start_ready),
		.core_param_valid(core_param_valid),
		.core_param_data(core_param_data),
		.core_param_ready(core_param_ready),
		.core_param_load_done(core_param_load_done),
		.core_signal_load_start(core_signal_load_start),
		.core_signal_load_start_ready(core_signal_load_start_ready),
		.core_signal_valid(core_signal_valid),
		.core_signal_data(core_signal_data),
		.core_signal_ready(core_signal_ready),
		.core_signal_load_done(core_signal_load_done),
		.core_start(core_start),
		.core_start_ready(core_start_ready),
		.core_busy(core_busy),
		.core_done(core_done),
		.core_readback_start(core_readback_start),
		.core_readback_start_ready(core_readback_start_ready),
		.core_readback_valid(core_readback_valid),
		.core_readback_ready(core_readback_ready),
		.core_readback_data(core_readback_data),
		.core_readback_index(core_readback_index),
		.core_readback_done(core_readback_done)
	);

	// Add user logic here
	CNN_Core_v3 cnn_core (
		.CLK(s00_axi_aclk),
		.RST(s00_axi_aresetn),
		.param_load_start(core_param_load_start),
		.param_load_start_ready(core_param_load_start_ready),
		.param_valid(core_param_valid),
		.param_data(core_param_data),
		.param_ready(core_param_ready),
		.param_load_done(core_param_load_done),
		.signal_load_start(core_signal_load_start),
		.signal_load_start_ready(core_signal_load_start_ready),
		.signal_valid(core_signal_valid),
		.signal_data(core_signal_data),
		.signal_ready(core_signal_ready),
		.signal_load_done(core_signal_load_done),
		.start(core_start),
		.start_ready(core_start_ready),
		.busy(core_busy),
		.done(core_done),
		.readback_start(core_readback_start),
		.readback_start_ready(core_readback_start_ready),
		.readback_valid(core_readback_valid),
		.readback_ready(core_readback_ready),
		.readback_data(core_readback_data),
		.readback_index(core_readback_index),
		.readback_done(core_readback_done)
	);

	// User logic ends

	endmodule
