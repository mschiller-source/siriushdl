#################################################################################
## NRAO ngVLA
#################################################################################
## VUnit Python compile script for verilog_axi library
#################################################################################
## Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
## Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
#################################################################################
from os.path import join
from vunit.sim_if.factory import SIMULATOR_FACTORY
def compile_verilog_axi(vu,script_dir,args):
   verilog_axi = vu.add_library("verilog_axi")
   verilog_axi.add_source_files(join(script_dir,"external_ip/verilog-axi/rtl/axi_adapter_wr.v"))
   verilog_axi.add_source_files(join(script_dir,"external_ip/verilog-axi/rtl/axi_adapter_rd.v"))
   verilog_axi.add_source_files(join(script_dir,"external_ip/verilog-axi/rtl/axi_adapter.v"))
   return verilog_axi
