set clk_port s00_axi_aclk
create_clock -name core_clock -period 20 [get_ports $clk_port]

set non_clk_inputs [lsearch -inline -all -not -exact [all_inputs] [get_ports $clk_port]]
set_input_delay 4 -clock core_clock $non_clk_inputs
set_output_delay 4 -clock core_clock [all_output]

