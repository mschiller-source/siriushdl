set QSYS_SIMDIR ..
source $QSYS_SIMDIR/mentor/msim_setup.tcl
set USER_DEFINED_VERILOG_COMPILE_OPTIONS +define+TOP_LEVEL_ENTITY_INSTANCE_PATH=test_jesd_inst
vcom ../../../ip/dbe_input_processor/testbench/quartus_ip/test_jesd.vhd
vcom -2008 ../../../ip/dbe_input_processor/testbench/tb_test_jesd_loopback.vhd
set TOP_LEVEL_NAME work.tb_test_jesd_loopback(tb_test_jesd_loopback_arch) 
do msim_setup.tcl
dev_com
com

#vlog ../../../ip/dbe_input_processor/testbench/quartus_ip/support_logic/test_jesd_auto_tiles.sv +define+TOP_LEVEL_ENTITY_INSTANCE_PATH=test_jesd_inst

set USER_DEFINED_ELAB_OPTIONS "-t 1fs"
elab_debug