#################################################################################
## NRAO ngVLA
#################################################################################
## VUnit Python compile script for wb2axip library
#################################################################################
## Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
## Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
#################################################################################
from os.path import join
from vunit.sim_if.factory import SIMULATOR_FACTORY
def compile_wb2axip(vu,script_dir,args):
  wb2axip = vu.add_library("wb2axip")
  wb2axip.add_source_files(join(script_dir,"external_ip/wb2axip/rtl/axis2mm.v"))
  wb2axip.add_source_files(join(script_dir,"external_ip/wb2axip/rtl/skidbuffer.v"))
  wb2axip.add_source_files(join(script_dir,"external_ip/wb2axip/rtl/wb2axip_afifo.v"))
  wb2axip.add_source_files(join(script_dir,"external_ip/wb2axip/rtl/wb2axip_sfifo.v"))
  wb2axip.add_source_files(join(script_dir,"external_ip/wb2axip/rtl/addrdecode.v"))
  wb2axip.add_source_files(join(script_dir,"external_ip/wb2axip/rtl/axisbroadcast.v"))
  wb2axip.add_source_files(join(script_dir,"external_ip/wb2axip/rtl/axixbar.v"))
  wb2axip.add_source_files(join(script_dir,"external_ip/wb2axip/rtl/axixclk.v"))
  return wb2axip
