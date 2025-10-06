#--------------------------------------------------------------------------------
#--
#-- Unit name:  run.py
#-- Created by: Matthew Schiller
#-- Description: Vunit testbenches
# Deprecated!  See run_vcst.py
#
#--------------------------------------------------------------------------------
#--Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
#-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
#--------------------------------------------------------------------------------
import os
import sys
from os.path import join, abspath, split,realpath,dirname
from pathlib import Path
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
#cli.parser.add_argument('--use_quartus_ip',action = 'store_true',help = 'Run with components that require Quartus IP')

args = cli.parse_args()
vu = VUnit.from_args(args = args)

vu.add_vhdl_builtins()  # type: ignore
vu.add_random()
vu.add_verification_components()
script_dir,_ = split(abspath(__file__))

# Compile Casper
sp.compile_casper(vu,script_dir,args)
# Compile Cern General Cores
cgc=sp.compile_cern_general_cores(vu,script_dir,args)
# Compile verilog_axi (required by wb2axip)
#verilog_axi = sp.compile_verilog_axi(vu,script_dir,args)
# Compile wb2axip (required by siriushdl)
#wb2axip = sp.compile_wb2axip(vu,script_dir,args)
# compile Siriushdl (no testbenches)
shdl = sp.compile_siriushdl(vu,script_dir,False,args)

#shdl.add_source_files("./ip/cc_bus_ack_sync/testbench/*.vhd",allow_empty=True)
#shdl.add_source_files("./ip/dual_port_memory/testbench/*.vhd",allow_empty=True)
#sp.tb_dual_port_memory_1_0_setup(shdl)
#shdl.add_source_files("./ip/fifo_sync/testbench/*.vhd",allow_empty=True)
#shdl.add_source_files("./ip/fifo_async/testbench/*.vhd",allow_empty=True)

# Round Sat actually has a setup script
#shdl.add_source_files("./ip/math_round_sat/testbench/*.vhd",allow_empty=True)
#sp.tb_math_round_sat_1_0_setup(shdl)

# Mult
#shdl.add_source_files("./ip/math_mult/testbench/*.vhd",allow_empty=True)

# Complex mult
#shdl.add_source_files("./ip/math_complex_mult/testbench/*.vhd",allow_empty=True)
#sp.tb_math_complex_mult_1_0_setup(shdl)

# Log10 mult
#shdl.add_source_files("./ip/math_log10/testbench/*.vhd",allow_empty=True)

# Dual time Multiplex CMult
#shdl.add_source_files("./ip/math_complex_mult_altiq_dual/testbench/*.vhd",allow_empty=True)

# AXImm_fpga_version
#shdl.add_source_files("./ip/aximm_fpga_version/testbench/*.vhd",allow_empty=True)


# axi Start packet generator
#shdl.add_source_files("./ip/axis_start_packet_generator/testbench/*.vhd",allow_empty=True)

# axi Buffer
#print("Trying to add axis buffer testbench")
#shdl.add_source_files(join(script_dir,"ip/axis_buffer/testbench/*.vhd"),allow_empty=True)
#if args.long:
#  sp.tb_axis_buffer_1_0_setup(shdl,vu,0)
#else:
#  sp.tb_axis_buffer_1_0_setup(shdl,vu,1)

# AXI width adapter
shdl.add_source_files("./ip/axis_width_adapter/testbench/*.vhd",allow_empty=True)
sp.tb_axis_width_adapter_1_0_setup(shdl,vu)


# Compile the AXIMM Fifo FPGA to SW block
#shdl.add_source_files("./ip/aximm_fifo_fpga_to_sw/testbench/*.vhd",allow_empty=True)
#sp.tb_aximm_fifo_fpga_to_sw_1_0_setup(shdl)


# compile the dsp_nci_block
#shdl.add_source_files("./ip/dsp_nci_spec_analyzer/testbench/*.vhd",allow_empty=True)
#if args.long:
#  sp.tb_dsp_nci_spec_analyzer_1_0_setup(shdl,0)
#else:
#  sp.tb_dsp_nci_spec_analyzer_1_0_setup(shdl,1)



#if args.use_quartus_ip:
#  #generate the JESD test IP required for the dbe_input_processor
#  ROOT = Path("./ip/dbe_input_processor/testbench/quartus_ip")
#  SIM_PATH = Path("./vunit_out")
# # the standard lib path started in the quartus_ip directory, which is not ideal
#  standard_lib_path = Path("../../../../vunit_out")
#  #ROOT / "sim"
#  quartus_project_file = str(Path(ROOT) / "test_jesd.qpf")
#  
#  lib_path = Path(SIM_PATH) / "quartus" / "verilog_libs" 
#  if Path(lib_path).exists(): # save time if the verilog_libs already exists, don't regenerate
#    elab_option = sp.add_quartus_ips(vu, SIM_PATH, standard_lib_path, quartus_project_file, 
#                        simulator='modelsim', ip_generation='yes', support_logic='yes',
#                        standard_lib='false', sim_lang='verilog')
#  else:
#    elab_option = sp.add_quartus_ips(vu, SIM_PATH, standard_lib_path, quartus_project_file, 
#                        simulator='modelsim', ip_generation='yes', support_logic='yes',
#                        standard_lib='true', sim_lang='verilog')
#  # if we are using Quartus IP we can compile the following code successfully and add those tests
#  shdl.add_source_files("./ip/dbe_input_processor/testbench/quartus_ip/test_jesd.vhd",allow_empty=True)
#  shdl.add_source_files("./ip/dbe_input_processor/testbench/tb_test_jesd_loopback.vhd",allow_empty=True)
# we don't use as many wild cards in this block, so we can exclude some testbenches if we don't have quartus IP compiled
#shdl.add_source_files("./ip/dbe_input_processor/testbench/pkg_dbe_input_processor_def.vhd",allow_empty=True)
#shdl.add_source_files("./ip/dbe_input_processor/testbench/tb_dbe_input_processor_1_0.vhd",allow_empty=True)
#sp.tb_dbe_input_processor_1_0_setup(shdl)
#sp.tb_jesd_input_processor_1_0_setup(shdl)


#shdl.add_source_files("./ip/jesd_ti_jmode30/testbench/tb_jesd204c_descrambler64_1_0.vhd",allow_empty=True)

#shdl.add_source_files("./ip/dbe_subband_generator/testbench/*.vhd",allow_empty=True)

#shdl.add_source_files("./ip/jesd_ti_jmode30/testbench/tb_jesd204c_crc12_1_0.vhd",allow_empty=True)


# compile math_casper_wb_fft_axi
# compile the dsp_nci_block
#shdl.add_source_files("./ip/math_casper_wb_fft_axi/testbench/*.vhd",allow_empty=True)
#sp.tb_math_casper_wb_fft_axi_setup_1_0(shdl)


#shdl.add_source_files("./ip/dbe_proto_top/hdl/*.vhd",allow_empty=True)
#shdl.add_source_files("./ip/dbe_proto_top/testbench/*.vhd",allow_empty=True)
#sp.tb_dbe_proto_top_setup_1_0(shdl)


# Run vunit function
#shdl.set_sim_option("nvc.elab_flags",["--relaxed"])
#shdl.set_sim_option("ghdl.sim_flags",["-frelaxed","-Wshared"])
cgc.add_compile_option("nvc.a_flags",["--relaxed"])
shdl.add_compile_option("nvc.a_flags",["--relaxed"])

#cgc.set_sim_option("ghdl.elab_flags",["-frelaxed","-Wshared"])
#cgc.set_sim_option("ghdl.sim_flags",["-frelaxed","-Wshared"])
shdl.set_sim_option("ghdl.elab_flags",["-frelaxed","-Wshared"])
shdl.set_sim_option("disable_ieee_warnings",1)
# Don't optimize in GUI mode
shdl.set_sim_option("modelsim.vsim_flags.gui",["-voptargs=+acc","-suppress 14408"])
shdl.set_sim_option("modelsim.vsim_flags",["-suppress 14408"])

vu.set_sim_option("ghdl.sim_flags",["--max-stack-alloc=8192"]) # type: ignore
vu.set_compile_option("ghdl.a_flags", ["-frelaxed","-fsynopsys","-fexplicit","-Wno-hide"]) # type: ignore
vu.set_sim_option("ghdl.elab_flags", ["-frelaxed","-fsynopsys","-fexplicit","--syn-binding"]) # type: ignore
#vu.set_sim_option("nvc.heap_size", "512m")
#vu.set_sim_option("nvc.global_flags", ["-M512m"])
#if args.use_quartus_ip:
#  # this inherrently assumes that testjesd is always instantiated in the top level testbench as test_jesd_inst
#  vu.set_sim_option("modelsim.vsim_flags", [elab_option,"-suppress 14408,16154"]) # type: ignore

vu.main()
