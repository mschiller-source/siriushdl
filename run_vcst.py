#--------------------------------------------------------------------------------
#--
#-- Unit name:  run_vcst.py
#-- Created by: Matthew Schiller
#-- Description: VCST (vunit AND cocotb combined) Top level testbench config
#
#--------------------------------------------------------------------------------
#--Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
#-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
#--------------------------------------------------------------------------------
import os
import sys
from os.path import join, abspath, split,realpath,dirname
from pathlib import Path
from vcst import VCST
from vunit import VUnit, VUnitCLI
from vunit.sim_if.factory import SIMULATOR_FACTORY
dir_path = os.path.dirname(os.path.realpath(__file__))
print(dir_path)
sys.path.append(dir_path)
path_to_siriushdl_ip = os.path.join(dir_path,"./sirius_python/")
sys.path.append(path_to_siriushdl_ip)
import sirius_python as sp

# Create VUnit instance by parsing command line arguments
#vu = VUnit.from_argv()
cli = VUnitCLI()
cli.parser.add_argument('--long',action = 'store_true',help = 'Run the long Tests')
cli.parser.add_argument('--versal',action = 'store_true',help = 'Run with Versal DSP components')
cli.parser.add_argument('--xilinx',action = 'store_true',help = 'Run with xilinx (pre-versal) DSP components')
cli.parser.add_argument('--use_quartus_ip',action = 'store_true',help = 'Run with components that require Quartus IP')

args = cli.parse_args()
vu = VCST.from_args(args = args)

vu.add_builtins() 
vu.add_random()
vu.add_verification_components()
# Create library 'lib'
cgc = vu.add_library("cern_general_cores")

# Add files from cern general cores
cgc.add_source_files("./external_ip/cern_general_cores/*.vhd",allow_empty=True)


shdl = vu.add_library("siriushdl")
shdl.add_source_files("./ip/pkg_siriushdl/hdl/*.vhd",allow_empty=True)
shdl.add_source_files("./ip/cc_pulse_sync/hdl/*.vhd",allow_empty=True)
shdl.add_source_files("./ip/cc_bus_ack_sync/hdl/*.vhd",allow_empty=True)
shdl.add_source_files("./ip/cc_bus_ack_sync/testbench/*.vhd",allow_empty=True)
shdl.add_source_files("./ip/dual_port_memory/hdl/*.vhd",allow_empty=True)
shdl.add_source_files("./ip/dual_port_memory/testbench/*.vhd",allow_empty=True)
sp.tb_dual_port_memory_1_0_setup(shdl)
shdl.add_source_files("./ip/fifo_sync/hdl/*.vhd",allow_empty=True)
shdl.add_source_files("./ip/fifo_sync/testbench/*.vhd",allow_empty=True)
shdl.add_source_files("./ip/fifo_async/hdl/*.vhd",allow_empty=True)
shdl.add_source_files("./ip/fifo_async/testbench/*.vhd",allow_empty=True)

# Round Sat actually has a setup script
shdl.add_source_files("./ip/math_round_sat/hdl/*.vhd",allow_empty=True)
shdl.add_source_files("./ip/math_round_sat/testbench/*.vhd",allow_empty=True)
#import_module("./ip/math_round_sat/testbench/tb_math_round_sat_1_0_setup.py")
#math_round_sat.setup(shdl)
sp.tb_math_round_sat_1_0_setup(shdl)

# Mult
shdl.add_source_files("./ip/math_mult/hdl/*.vhd",allow_empty=True)
shdl.add_source_files("./ip/math_mult/testbench/*.vhd",allow_empty=True)

# Complex mult
shdl.add_source_files("./ip/math_complex_mult/hdl/*.vhd",allow_empty=True)
shdl.add_source_files("./ip/math_complex_mult/testbench/*.vhd",allow_empty=True)
sp.tb_math_complex_mult_1_0_setup(shdl)

# Log10 mult
shdl.add_source_files("./ip/math_log10/hdl/*.vhd",allow_empty=True)
shdl.add_source_files("./ip/math_log10/testbench/*.vhd",allow_empty=True)

# Dual time Multiplex CMult
shdl.add_source_files("./ip/math_complex_mult_altiq_dual/hdl/*.vhd",allow_empty=True)
shdl.add_source_files("./ip/math_complex_mult_altiq_dual/testbench/*.vhd",allow_empty=True)

# AXImm_fpga_version
shdl.add_source_files("./ip/aximm_fpga_version/hdl/*.vhd",allow_empty=True)
shdl.add_source_files("./ip/aximm_fpga_version/testbench/*.vhd",allow_empty=True)


# axi Start packet generator
shdl.add_source_files("./ip/axis_start_packet_generator/hdl/*.vhd",allow_empty=True)
shdl.add_source_files("./ip/axis_start_packet_generator/testbench/*.vhd",allow_empty=True)

# axi reset
shdl.add_source_files("./ip/aximm_reset/hdl/*.vhd",allow_empty=True)

# clock checker
shdl.add_source_files("./ip/clock_checker/hdl/*.vhd",allow_empty=True)
# axi Buffer
shdl.add_source_files("./ip/axis_buffer/hdl/*.vhd",allow_empty=True)
shdl.add_source_files("./ip/axis_buffer/testbench/*.vhd",allow_empty=True)
if args.long:
  sp.tb_axis_buffer_1_0_setup(shdl,vu,0)
else:
  sp.tb_axis_buffer_1_0_setup(shdl,vu,1)

# AXI width adapter
shdl.add_source_files("./ip/axis_width_adapter/hdl/*.vhd",allow_empty=True)
shdl.add_source_files("./ip/axis_width_adapter/testbench/*.vhd",allow_empty=True)
sp.tb_axis_width_adapter_1_0_setup(shdl,vu)


# Compile the AXIMM Fifo FPGA to SW block
shdl.add_source_files("./ip/aximm_fifo_fpga_to_sw/hdl/*.vhd",allow_empty=True)
shdl.add_source_files("./ip/aximm_fifo_fpga_to_sw/testbench/*.vhd",allow_empty=True)
sp.tb_aximm_fifo_fpga_to_sw_1_0_setup(shdl)


# compile the dsp_nci_block
shdl.add_source_files("./ip/dsp_nci_spec_analyzer/hdl/*.vhd",allow_empty=True)
shdl.add_source_files("./ip/dsp_nci_spec_analyzer/testbench/*.vhd",allow_empty=True)
if args.long:
  sp.tb_dsp_nci_spec_analyzer_1_0_setup(shdl,0)
else:
  sp.tb_dsp_nci_spec_analyzer_1_0_setup(shdl,1)

script_dir,_ = split(abspath(__file__))
lib_altera_mf = vu.add_library("altera_mf")
lib_altera_mf.add_source_file(join(script_dir, "external_ip/casper_dspdevel/intel/altera_mf/altera_mf_components.vhd"))
altera_mf_source_file = lib_altera_mf.add_source_file(join(script_dir, "external_ip/casper_dspdevel/intel/altera_mf/altera_mf.vhd"))

if args.use_quartus_ip:
  #generate the JESD test IP required for the dbe_input_processor
  ROOT = Path("./ip/dbe_input_processor/testbench/quartus_ip")
  SIM_PATH = Path("./vunit_out")
  # the standard lib path started in the quartus_ip directory, which is not ideal
  standard_lib_path = Path("../../../../vunit_out")
  #ROOT / "sim"
  quartus_project_file = str(Path(ROOT) / "test_jesd.qpf")
  
  lib_path = Path(SIM_PATH) / "quartus" / "verilog_libs" 
  if Path(lib_path).exists(): # save time if the verilog_libs already exists, don't regenerate
    elab_option = sp.add_quartus_ips(vu, SIM_PATH, standard_lib_path, quartus_project_file, 
                        simulator='modelsim', ip_generation='yes', support_logic='yes',
                        standard_lib='false', sim_lang='verilog')
  else:
    elab_option = sp.add_quartus_ips(vu, SIM_PATH, standard_lib_path, quartus_project_file, 
                        simulator='modelsim', ip_generation='yes', support_logic='yes',
                        standard_lib='true', sim_lang='verilog')
  # if we are using Quartus IP we can compile the following code successfully and add those tests
  shdl.add_source_files("./ip/dbe_input_processor/testbench/quartus_ip/test_jesd.vhd",allow_empty=True)
  shdl.add_source_files("./ip/dbe_input_processor/testbench/tb_test_jesd_loopback.vhd",allow_empty=True)
# we don't use as many wild cards in this block, so we can exclude some testbenches if we don't have quartus IP compiled
shdl.add_source_files("./ip/dbe_input_processor/hdl/*.vhd",allow_empty=True)
shdl.add_source_files("./ip/dbe_input_processor/testbench/pkg_dbe_input_processor_def.vhd",allow_empty=True)
shdl.add_source_files("./ip/dbe_input_processor/testbench/tb_dbe_input_processor_1_0.vhd",allow_empty=True)
sp.tb_dbe_input_processor_1_0_setup(shdl)
#sp.tb_jesd_input_processor_1_0_setup(shdl)


# Add the Jesd Blocks
shdl.add_source_files("./ip/jesd_ti_jmode30/hdl/*.vhd",allow_empty=True)
shdl.add_source_files("./ip/jesd_ti_jmode30/testbench/*.vhd",allow_empty=True)
# this has a cocotb testbench, but we add that manually from the sirirpus python script
sp.tb_jesd_ti_jmode30_1_0(shdl,vu,Path(os.path.abspath(Path(__file__).parent)))

# The datacollector block uses several Verilog files from external libraries we need to place them into libraries
verilog_axi = vu.add_library("verilog_axi")


verilog_axi.add_source_files(join(script_dir,"external_ip/verilog-axi/rtl/axi_adapter_wr.v"))
verilog_axi.add_source_files(join(script_dir,"external_ip/verilog-axi/rtl/axi_adapter_rd.v"))
verilog_axi.add_source_files(join(script_dir,"external_ip/verilog-axi/rtl/axi_adapter.v"))

#verilog_axi.add_source_files(join(script_dir,"external_ip/verilog-axi/rtl/*.v"))
wb2axip = vu.add_library("wb2axip")
#wb2axip.add_source_files(join(script_dir,"external_ip/wb2axip/rtl/*.v"))
wb2axip.add_source_files(join(script_dir,"external_ip/wb2axip/rtl/axis2mm.v"))
wb2axip.add_source_files(join(script_dir,"external_ip/wb2axip/rtl/skidbuffer.v"))
wb2axip.add_source_files(join(script_dir,"external_ip/wb2axip/rtl/wb2axip_afifo.v"))
wb2axip.add_source_files(join(script_dir,"external_ip/wb2axip/rtl/wb2axip_sfifo.v"))
wb2axip.add_source_files(join(script_dir,"external_ip/wb2axip/rtl/addrdecode.v"))
wb2axip.add_source_files(join(script_dir,"external_ip/wb2axip/rtl/axisbroadcast.v"))
wb2axip.add_source_files(join(script_dir,"external_ip/wb2axip/rtl/axixbar.v"))
wb2axip.add_source_files(join(script_dir,"external_ip/wb2axip/rtl/axixclk.v"))
# Finally we can add the VHDL wrappers for those
shdl.add_source_files("./ip/aximm_adapter/hdl/*.vhd",allow_empty=True)
shdl.add_source_files("./ip/aximm_cc/hdl/*.vhd",allow_empty=True)
shdl.add_source_files("./ip/aximm_cross_bar/hdl/*.vhd",allow_empty=True)

# this testbench isn't ready yet
#shdl.add_source_files("./ip/aximm_cross_bar/testbench/*.vhd",allow_empty=True)

shdl.add_source_files("./ip/axis_to_aximm/hdl/*.vhd",allow_empty=True)
shdl.add_source_files("./ip/aximm_datacollector_ddr/hdl/*.vhd",allow_empty=True)
shdl.add_source_files("./ip/aximm_datacollector_ddr/testbench/*.vhd",allow_empty=True)
sp.tb_aximm_datacollector_ddr_1_0(shdl,vu,Path(os.path.abspath(Path(__file__).parent)))

shdl.add_source_files("./ip/dbe_subband_generator/hdl/*.vhd",allow_empty=True)
shdl.add_source_files("./ip/dbe_subband_generator/testbench/*.vhd",allow_empty=True)
sp.tb_dbe_subband_generator_overlap_buffer_1_0(shdl,vu,Path(os.path.abspath(Path(__file__).parent)))
sp.tb_dbe_subband_generator_scheduler_1_0(shdl,vu,Path(os.path.abspath(Path(__file__).parent)))

shdl.add_source_files("./ip/axis_broadcast/hdl/*.vhd",allow_empty=True)

# Compile Casper Libs
lib_xpm = vu.add_library("xpm")
lib_xpm.add_source_files(join(script_dir, "external_ip/casper_dspdevel/xilinx/xpm_vhdl/src/xpm/xpm_VCOMP.vhd"))
xpm_source_file_base = lib_xpm.add_source_file(join(script_dir, "external_ip/casper_dspdevel/xilinx/xpm_vhdl/src/xpm/xpm_memory/hdl/xpm_memory_base.vhd"))
xpm_source_file_sdpram = lib_xpm.add_source_file(join(script_dir, "external_ip/casper_dspdevel/xilinx/xpm_vhdl/src/xpm/xpm_memory/hdl/xpm_memory_sdpram.vhd"))
xpm_source_file_tdpram = lib_xpm.add_source_file(join(script_dir, "external_ip/casper_dspdevel/xilinx/xpm_vhdl/src/xpm/xpm_memory/hdl/xpm_memory_tdpram.vhd"))
xpm_source_file_tdpram = lib_xpm.add_source_file(join(script_dir, "external_ip/casper_dspdevel/xilinx/xpm_vhdl/src/xpm/xpm_memory/hdl/xpm_memory_sprom.vhd"))
xpm_source_file_tdpram = lib_xpm.add_source_file(join(script_dir, "external_ip/casper_dspdevel/xilinx/xpm_vhdl/src/xpm/xpm_memory/hdl/xpm_memory_dprom.vhd"))
xpm_source_file_sdpram.add_dependency_on(xpm_source_file_base)
xpm_source_file_tdpram.add_dependency_on(xpm_source_file_base)

ip_xpm_mult_lib = vu.add_library("ip_xpm_mult_lib", allow_duplicate=True)
ip_cmult_3dsp = ip_xpm_mult_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/ip_xpm/mult/ip_cmult_rtl_3dsp.vhd"))
ip_cmult_4dsp = ip_xpm_mult_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/ip_xpm/mult/ip_cmult_rtl_4dsp.vhd"))

ip_stratixiv_mult_lib = vu.add_library("ip_stratixiv_mult_lib", allow_duplicate=True)
ip_stratixiv_complex_mult_rtl = ip_stratixiv_mult_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/ip_stratixiv/mult/ip_stratixiv_complex_mult_rtl.vhd"))
ip_stratixiv_complex_mult = ip_stratixiv_mult_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/ip_stratixiv/mult/ip_stratixiv_complex_mult.vhd"))
ip_stratixiv_complex_mult.add_dependency_on(altera_mf_source_file)

# XPM RAM library
ip_xpm_ram_lib = vu.add_library("ip_xpm_ram_lib")
ip_xpm_file_cr_cw = ip_xpm_ram_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/ip_xpm/ram/ip_xpm_ram_cr_cw.vhd"))
ip_xpm_file_cr_cw.add_dependency_on(xpm_source_file_sdpram)
ip_xpm_file_crw_crw = ip_xpm_ram_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/ip_xpm/ram/ip_xpm_ram_crw_crw.vhd"))
ip_xpm_file_crw_crw.add_dependency_on(xpm_source_file_tdpram)
ip_xpm_file_crw_crw = ip_xpm_ram_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/ip_xpm/ram/ip_xpm_rom_r_r.vhd"))
ip_xpm_file_crw_crw.add_dependency_on(xpm_source_file_tdpram)

# STRATIXIV RAM Library
ip_stratixiv_ram_lib = vu.add_library("ip_stratixiv_ram_lib")
ip_stratix_file_cr_cw = ip_stratixiv_ram_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/ip_stratixiv/ram/ip_stratixiv_ram_cr_cw.vhd"))
ip_stratix_file_crw_crw = ip_stratixiv_ram_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/ip_stratixiv/ram/ip_stratixiv_ram_crw_crw.vhd"))
ip_stratix_file_cr_cw.add_dependency_on(altera_mf_source_file)
ip_stratix_file_crw_crw.add_dependency_on(altera_mf_source_file)

# COMMON COMPONENTS Library 
common_components_lib = vu.add_library("common_components_lib")
common_components_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/common_components/common_pipeline.vhd"))
common_components_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/common_components/common_bit_delay.vhd"))
common_components_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/common_components/common_pipeline_sl.vhd"))
common_components_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/common_components/common_delay.vhd"))
common_components_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/common_components/common_select_symbol.vhd"))
common_components_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/common_components/common_components_pkg.vhd"))

# COMMON PACKAGE Library
common_pkg_lib = vu.add_library("common_pkg_lib")
common_pkg_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/common_pkg/fixed_float_types_c.vhd"))
if SIMULATOR_FACTORY.select_simulator().name == "ghdl" or SIMULATOR_FACTORY.select_simulator().name == "nvc": # type: ignore
    common_pkg_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/common_pkg/fixed_generic_pkg_2008redirect.vhdl"))
    common_pkg_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/common_pkg/float_generic_pkg_2008redirect.vhdl"))
    common_pkg_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/common_pkg/float_pkg_c_2008redirect.vhdl"))
    common_pkg_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/common_pkg/fixed_pkg_c_2008redirect.vhdl"))
else:
    # use the "hacked" up VHDL93 version in other simulators 
    common_pkg_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/common_pkg/fixed_pkg_c.vhd"))
    common_pkg_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/common_pkg/float_pkg_c.vhd")) 
common_pkg_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/common_pkg/common_pkg.vhd"))
common_pkg_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/common_pkg/common_str_pkg.vhd"))
common_pkg_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/common_pkg/tb_common_pkg.vhd"))
common_pkg_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/common_pkg/common_lfsr_sequences_pkg.vhd"))

# TECHNOLOGY Library
technology_lib = vu.add_library("technology_lib")
if args.xilinx:
    technology_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/technology/technology_select_pkg.vhd"))
elif args.versal:
    technology_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/technology/technology_select_pkg_versal.vhd"))
else:
    # default to agilex
    technology_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/technology/technology_select_pkg_agilex.vhd"))
    
# COMMON COUNTER Library
casper_counter_lib = vu.add_library("casper_counter_lib")
casper_counter_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_counter/common_counter.vhd"))

# CASPER ADDER Library
casper_adder_lib = vu.add_library("casper_adder_lib")
casper_adder_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/casper_adder/common_add_sub.vhd"))

# CASPER MUlTIPLIER Library
casper_multiplier_lib = vu.add_library("casper_multiplier_lib")
casper_multiplier_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_multiplier/tech_mult_component.vhd"))
tech_complex_mult = casper_multiplier_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_multiplier/tech_complex_mult.vhd"))
casper_multiplier_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_multiplier/tech_agilex_versal_cmult.vhd"))
casper_multiplier_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_multiplier/common_complex_mult.vhd"))
tech_complex_mult.add_dependency_on(ip_cmult_3dsp)
tech_complex_mult.add_dependency_on(ip_cmult_4dsp)
tech_complex_mult.add_dependency_on(ip_stratixiv_complex_mult)
tech_complex_mult.add_dependency_on(ip_stratixiv_complex_mult_rtl)

# CASPER MULTIPLEXER Library
casper_multiplexer_lib = vu.add_library("casper_multiplexer_lib")
casper_multiplexer_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/casper_multiplexer/common_multiplexer.vhd"))
casper_multiplexer_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/casper_multiplexer/common_zip.vhd"))
casper_multiplexer_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/casper_multiplexer/common_demultiplexer.vhd"))

# CASPER REQUANTIZE Library
casper_requantize_lib = vu.add_library("casper_requantize_lib")
casper_requantize_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_requantize/common_round.vhd"))
casper_requantize_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_requantize/common_resize.vhd"))
casper_requantize_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_requantize/common_requantize.vhd"))
casper_requantize_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_requantize/r_shift_requantize.vhd"))

# CASPER RAM Library
casper_ram_lib = vu.add_library("casper_ram_lib")
casper_ram_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_ram/common_ram_pkg.vhd"))
casper_ram_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_ram/tech_memory_component_pkg.vhd"))
casper_ram_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_ram/tech_memory_ram_crw_crw.vhd"))
casper_ram_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_ram/tech_memory_ram_cr_cw.vhd"))
casper_ram_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_ram/tech_memory_rom_r.vhd"))
casper_ram_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_ram/tech_memory_rom_r_r.vhd"))
casper_ram_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_ram/common_ram_crw_crw.vhd"))
casper_ram_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_ram/common_ram_rw_rw.vhd"))
casper_ram_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_ram/common_rom_r_r.vhd"))
casper_ram_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_ram/common_ram_r_w.vhd"))
casper_ram_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_ram/common_paged_ram_r_w.vhd"))
casper_ram_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_ram/common_paged_ram_rw_rw.vhd"))
casper_ram_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_ram/common_paged_ram_crw_crw.vhd"))

# CASPER MEM Library
casper_mm_lib = vu.add_library("casper_mm_lib")
casper_mm_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/casper_mm/tb_common_mem_pkg.vhd"))

# CASPER SIM TOOLS Library
casper_sim_tools_lib =vu.add_library("casper_sim_tools_lib")
casper_sim_tools_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/casper_sim_tools/common_wideband_data_scope.vhd"))

r2sdf_fft_lib = vu.add_library("r2sdf_fft_lib")
r2sdf_fft_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/r2sdf_fft/rTwoBF.vhd"))
r2sdf_fft_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/r2sdf_fft/rTwoBFStage.vhd"))
r2sdf_fft_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/r2sdf_fft/rTwoOrder.vhd"))
r2sdf_fft_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/r2sdf_fft/twiddlesPkg.vhd"))
r2sdf_fft_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/r2sdf_fft/rTwoSDFPkg.vhd"))
r2sdf_fft_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/r2sdf_fft/rTwoWeights.vhd"))
r2sdf_fft_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/r2sdf_fft/rTwoWMul.vhd"))
r2sdf_fft_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/r2sdf_fft/rTwoSDFStage.vhd"))
r2sdf_fft_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/r2sdf_fft/rTwoSDF.vhd"))

wb_fft_lib = vu.add_library("wb_fft_lib")
wb_fft_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/casper_wb_fft/fft_sepa.vhd"))
wb_fft_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/casper_wb_fft/fft_gnrcs_intrfcs_pkg.vhd"))
wb_fft_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/casper_wb_fft/tb_fft_pkg.vhd"))
wb_fft_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/casper_wb_fft/fft_reorder_sepa_pipe.vhd"))
wb_fft_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/casper_wb_fft/fft_r2_pipe.vhd"))
wb_fft_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/casper_wb_fft/fft_r2_bf_par.vhd"))
wb_fft_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/casper_wb_fft/fft_r2_par.vhd"))
wb_fft_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/casper_wb_fft/fft_sepa_wide.vhd"))
wb_fft_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/casper_wb_fft/fft_r2_wide.vhd"))

# compile math_casper_wb_fft_axi
# compile the dsp_nci_block
shdl.add_source_files("./ip/math_casper_wb_fft_axi/hdl/*.vhd",allow_empty=True)
shdl.add_source_files("./ip/math_casper_wb_fft_axi/testbench/*.vhd",allow_empty=True)
sp.tb_math_casper_wb_fft_axi_setup_1_0(shdl)
sp.tb_math_casper_wb_fft_dbe_axi_2_0(shdl,vu,Path(os.path.abspath(Path(__file__).parent)))

# compile the DBE proto top
shdl.add_source_files("./ip/dbe_proto_top/hdl/*.vhd",allow_empty=True)
shdl.add_source_files("./ip/dbe_proto_top/testbench/dbe_proto_top_intel_demo_cocotb_1_0.vhd",allow_empty=True)
sp.tb_dbe_proto_top_setup_1_0(shdl,vu,Path(os.path.abspath(Path(__file__).parent)))


# Run vunit function
shdl.add_compile_option("modelsim.vcom_flags",["+acc"])
shdl.add_compile_option("ghdl.a_flags",["-frelaxed","-Wshared"])
#shdl.add_compile_option("nvc.a_flags",["--relaxed"])
shdl.set_sim_option("ghdl.elab_flags",["-frelaxed","-Wshared"])
#shdl.set_sim_option("nvc.elab_flags",["--relaxed"])
#shdl.set_sim_option("ghdl.sim_flags",["-frelaxed","-Wshared"])
cgc.add_compile_option("ghdl.a_flags",["-frelaxed","-Wshared","-Whide"])
#cgc.add_compile_option("nvc.a_flags",["--relaxed"])

#cgc.set_sim_option("ghdl.elab_flags",["-frelaxed","-Wshared"])
#cgc.set_sim_option("ghdl.sim_flags",["-frelaxed","-Wshared"])
shdl.set_sim_option("disable_ieee_warnings",1)
# Don't optimize in GUI mode
shdl.set_sim_option("modelsim.vsim_flags.gui",["-voptargs=+acc","-suppress 14408"])
shdl.set_sim_option("modelsim.vsim_flags",["-suppress 14408"])
vu.set_sim_option("ghdl.sim_flags",["--max-stack-alloc=8192"]) # type: ignore
vu.set_compile_option("ghdl.a_flags", ["-frelaxed","-fsynopsys","-fexplicit","-Wno-hide"]) # type: ignore
vu.set_sim_option("ghdl.elab_flags", ["-frelaxed","-fsynopsys","-fexplicit","--syn-binding"]) # type: ignore
#vu.set_sim_option("nvc.heap_size", "512m")
#vu.set_sim_option("nvc.global_flags", ["-M512m"])
if args.use_quartus_ip:
  # this inherrently assumes that testjesd is always instantiated in the top level testbench as test_jesd_inst
  vu.set_sim_option("modelsim.vsim_flags", [elab_option,"-suppress 14408,16154"]) # type: ignore

vu.main()
 # type: ignore