#################################################################################
## NRAO ngVLA
#################################################################################
## VUnit Python run script for NCO design
#################################################################################
## Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
## Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
#################################################################################
###############################
# Imports
###############################
import os
import sys
from os.path import join, abspath, split,realpath,dirname
from pathlib import Path
from vunit import VUnit, VUnitCLI
from vcst import VCST
from vunit.sim_if.factory import SIMULATOR_FACTORY

# Setup paths to point to Sirius Python modules
dir_path = os.path.dirname(os.path.realpath(__file__))
print(dir_path)
sys.path.append(dir_path)
path_to_siriushdl_ip = os.path.join(dir_path,"./sirius_python/")
sys.path.append(path_to_siriushdl_ip)
import sirius_python as sp

###############################
# VUnit setup
###############################
# Create VUnit instance by parsing command line arguments
cli = VUnitCLI()
cli.parser.add_argument('--versal',action = 'store_true',help = 'Run with Versal DSP components')
cli.parser.add_argument('--xilinx',action = 'store_true',help = 'Run with xilinx (pre-versal) DSP components')
args = cli.parse_args()
#vu = VUnit.from_args(args = args)
vu = VCST.from_args(args = args)

# Include libraries built in to VUnit
vu.add_builtins() 
vu.add_verification_components()

script_dir,_ = split(abspath(__file__))

###############################
# Compile Libraries
###############################
# Compile Casper
sp.compile_casper(vu,script_dir,args)

# Compile Cern General Cores
cgc=sp.compile_cern_general_cores(vu,script_dir,args)

# Compile Siriushdl (no testbenches)
shdl = sp.compile_siriushdl(vu,script_dir,None)

###############################
# Add library source files
###############################
verilog_axi = vu.add_library("verilog_axi")
verilog_axi.add_source_files(join(script_dir,"external_ip/verilog-axi/rtl/axi_adapter_wr.v"))
verilog_axi.add_source_files(join(script_dir,"external_ip/verilog-axi/rtl/axi_adapter_rd.v"))
verilog_axi.add_source_files(join(script_dir,"external_ip/verilog-axi/rtl/axi_adapter.v"))

wb2axip = vu.add_library("wb2axip")
wb2axip.add_source_files(join(script_dir,"external_ip/wb2axip/rtl/axis2mm.v"))
wb2axip.add_source_files(join(script_dir,"external_ip/wb2axip/rtl/skidbuffer.v"))
wb2axip.add_source_files(join(script_dir,"external_ip/wb2axip/rtl/wb2axip_afifo.v"))
wb2axip.add_source_files(join(script_dir,"external_ip/wb2axip/rtl/wb2axip_sfifo.v"))
wb2axip.add_source_files(join(script_dir,"external_ip/wb2axip/rtl/addrdecode.v"))
wb2axip.add_source_files(join(script_dir,"external_ip/wb2axip/rtl/axisbroadcast.v"))
wb2axip.add_source_files(join(script_dir,"external_ip/wb2axip/rtl/axixbar.v"))
wb2axip.add_source_files(join(script_dir,"external_ip/wb2axip/rtl/axixclk.v"))

# Finally we can add the VHDL wrappers using verilog_axi and wb2axip
shdl.add_source_files("./ip/aximm_adapter/hdl/*.vhd",allow_empty=True)
shdl.add_source_files("./ip/aximm_cc/hdl/*.vhd",allow_empty=True)
shdl.add_source_files("./ip/aximm_cross_bar/hdl/*.vhd",allow_empty=True)
shdl.add_source_files("./ip/axis_to_aximm/hdl/*.vhd",allow_empty=True)
shdl.add_source_files("./ip/aximm_datacollector_ddr/hdl/*.vhd",allow_empty=True)
shdl.add_source_files("./ip/axis_broadcast/hdl/*.vhd",allow_empty=True)
#shdl.add_source_files("./ip/dbe_proto_top/hdl/*.vhd",allow_empty=True)

###############################
# Add Testbenches
###############################
# Add Test benches relevant to this script
shdl.add_source_files("".join([script_dir, "/ip/pkg_ethernet/testbench/*.vhd"]),allow_empty=True)
shdl.add_source_files("".join([script_dir, "/ip/dbe_switch/testbench/tb_packet_filter_1_0.vhd"]),allow_empty=True)
shdl.add_source_files("".join([script_dir, "/ip/dbe_switch/testbench/dbe_switch_cocotb_1_0.vhd"]),allow_empty=True)
shdl.add_source_files("".join([script_dir, "/ip/dbe_output_packetizer/testbench/*.vhd"]),allow_empty=True)

###############################
# Setup Testbenches
###############################

# Setup the test configurations for tb_math_mult_wide_1_0
sp.tb_seg_bus_bfm_1_0_setup(shdl)
sp.tb_packet_filter_1_0_setup(shdl)
sp.tb_dbe_switch_1_0_setup(shdl,vu,Path(os.path.abspath(Path(__file__).parent)))
sp.tb_dbe_output_packetizer_1_0_setup(shdl,vu,Path(os.path.abspath(Path(__file__).parent)))

###############################
# GHDL Options
###############################
shdl.set_sim_option("ghdl.elab_flags",["-frelaxed","-Wshared"])
shdl.set_sim_option("disable_ieee_warnings",1)

vu.set_sim_option("ghdl.sim_flags",["--max-stack-alloc=8192"]) # type: ignore
vu.set_compile_option("ghdl.a_flags", ["-frelaxed","-fsynopsys","-fexplicit","-Wno-hide"]) # type: ignore
vu.set_sim_option("ghdl.elab_flags", ["-frelaxed","-fsynopsys","-fexplicit","--syn-binding"]) # type: ignore

###############################
# Questa Options
###############################
# Basic VCOM options for Questa
vu.add_compile_option("modelsim.vcom_flags", ["-2008", "+acc"])

# Test bench specific sim options
# Use set_sim_options which overrides the vsim_flags
# Use these to clear out the 
vu.set_sim_option("modelsim.vsim_flags", ["-t 1ps", "+vhdlvariable", "-fatal 86"])

###############################
# Main
###############################
vu.main()
