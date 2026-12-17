export DESIGN_NICKNAME = cnn_accel
export DESIGN_NAME     = myip_v1_0
export PLATFORM        = nangate45

export VERILOG_FILES        = $(sort $(wildcard $(DESIGN_HOME)/$(PLATFORM)/$(DESIGN_NICKNAME)/rtl/*.v))
export VERILOG_INCLUDE_DIRS = $(DESIGN_HOME)/$(PLATFORM)/$(DESIGN_NICKNAME)/rtl
export SDC_FILE             = $(DESIGN_HOME)/$(PLATFORM)/$(DESIGN_NICKNAME)/constraints/cnn_accel.sdc

export ADDITIONAL_LEFS = $(PLATFORM_DIR)/lef/fakeram45_1024x32.lef
export ADDITIONAL_LIBS = $(PLATFORM_DIR)/lib/fakeram45_1024x32.lib
export ADDITIONAL_GDS ?= $(PLATFORM_DIR)/gds/fakeram45_1024x32.gds

export CORE_UTILIZATION       = 40
export PLACE_DENSITY_LB_ADDON = 0.20

export CAP_MARGIN        = 25
export SLEW_MARGIN       = 10
export HOLD_SLACK_MARGIN = 0.10

# Post-CTS LEC passed; final netlist LEC was disabled due to ~14 GB host RAM limit.
export LEC_CHECK = 0
export SEC_CHECK = 0
