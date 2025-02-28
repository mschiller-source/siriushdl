from os.path import join
from vunit.sim_if.factory import SIMULATOR_FACTORY
def compile_cern_general_cores(vu,script_dir,args):
  # Create library 'cern_general_cores'
  cgc = vu.add_library("cern_general_cores")
  # Add files from cern general cores
  cgc.add_source_files(join(script_dir,"external_ip/cern_general_cores/*.vhd"),allow_empty=True)
  cgc.add_compile_option("ghdl.a_flags",["-frelaxed","-Wshared","-Whide"])
  #cgc.add_compile_option("nvc.a_flags",["--relaxed"])
  return cgc
