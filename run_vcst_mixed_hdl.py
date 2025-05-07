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
script_dir,_ = split(abspath(__file__))

# Compile Casper
sp.compile_casper(vu,script_dir,args)
# Compile Cern General Cores
cgc=sp.compile_cern_general_cores(vu,script_dir,args)
# compile Siriushdl (no testbenches)
shdl = sp.compile_siriushdl(vu,script_dir,args)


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
shdl.add_source_files(join(script_dir,"ip/aximm_adapter/hdl/*.vhd"),allow_empty=True)
shdl.add_source_files(join(script_dir,"ip/aximm_cc/hdl/*.vhd"),allow_empty=True)
shdl.add_source_files(join(script_dir,"ip/aximm_cross_bar/hdl/*.vhd"),allow_empty=True)

shdl.add_source_files(join(script_dir,"ip/axis_to_aximm/hdl/*.vhd"),allow_empty=True)
shdl.add_source_files(join(script_dir,"ip/aximm_datacollector_ddr/hdl/*.vhd"),allow_empty=True)
shdl.add_source_files(join(script_dir,"ip/aximm_datacollector_ddr/testbench/*.vhd"),allow_empty=True)
sp.tb_aximm_datacollector_ddr_1_0(shdl,vu,Path(os.path.abspath(Path(__file__).parent)))
sp.tb_aximm_datacollector_ddr_2_0(shdl,vu,Path(os.path.abspath(Path(__file__).parent)))
shdl.add_source_files(join(script_dir,"ip/axis_broadcast/hdl/*.vhd"),allow_empty=True)

# Add the Jesd Blocks
shdl.add_source_files(join(script_dir,"ip/jesd_ti_jmode30/testbench/*.vhd"),allow_empty=True)
# this has a cocotb testbench, but we add that manually from the sirirpus python script
sp.tb_jesd_ti_jmode30_1_0(shdl,vu,Path(os.path.abspath(Path(__file__).parent)))

#shdl.add_source_files(join(script_dir,"ip/dbe_subband_generator/hdl/*.vhd",allow_empty=True)
#shdl.add_source_files(join(script_dir,"ip/dbe_subband_generator/testbench/*.vhd",allow_empty=True)
#sp.tb_dbe_subband_generator_overlap_buffer_1_0(shdl,vu,Path(os.path.abspath(Path(__file__).parent)))
#sp.tb_dbe_subband_generator_scheduler_1_0(shdl,vu,Path(os.path.abspath(Path(__file__).parent)))

#shdl.add_source_files(join(script_dir,"ip/math_casper_wb_fft_axi/hdl/*.vhd",allow_empty=True)
#shdl.add_source_files(join(script_dir,"ip/math_casper_wb_fft_axi/testbench/*.vhd",allow_empty=True)
#sp.tb_math_casper_wb_fft_axi_setup_1_0(shdl)
#sp.tb_math_casper_wb_fft_dbe_axi_2_0(shdl,vu,Path(os.path.abspath(Path(__file__).parent)))


#cgc.set_sim_option("ghdl.elab_flags",["-frelaxed","-Wshared"])
#cgc.set_sim_option("ghdl.sim_flags",["-frelaxed","-Wshared"])
shdl.set_sim_option("ghdl.elab_flags",["-frelaxed","-Wshared"])
shdl.set_sim_option("disable_ieee_warnings",1)
# Don't optimize in GUI mode
shdl.set_sim_option("modelsim.vsim_flags.gui",["-voptargs=+acc","-suppress 14408"])
shdl.set_sim_option("modelsim.vsim_flags",["-voptargs=+acc","-suppress 14408"])

vu.set_sim_option("ghdl.sim_flags",["--max-stack-alloc=8192"]) # type: ignore
vu.set_compile_option("ghdl.a_flags", ["-frelaxed","-fsynopsys","-fexplicit","-Wno-hide"]) # type: ignore
vu.set_sim_option("ghdl.elab_flags", ["-frelaxed","-fsynopsys","-fexplicit","--syn-binding"]) # type: ignore
#vu.set_sim_option("nvc.heap_size", "512m")
#vu.set_sim_option("nvc.global_flags", ["-M512m"]) # type: ignore
#if args.use_quartus_ip:
#  # this inherrently assumes that testjesd is always instantiated in the top level testbench as test_jesd_inst
#  vu.set_sim_option("modelsim.vsim_flags", [elab_option,"-suppress 14408,16154"]) # type: ignore

vu.main()
