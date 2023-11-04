import os
import sys
from vunit import VUnit, VUnitCLI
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
args = cli.parse_args()
vu = VUnit.from_args(args = args)

vu.add_vhdl_builtins() 
vu.add_random()
vu.add_verification_components()
# Create library 'lib'
cgc = vu.add_library("cern_general_cores")

# Add files from cern general cores
cgc.add_source_files("./external_ip/cern_general_cores/*.vhd",allow_empty=True)


shdl = vu.add_library("siriushdl")
shdl.add_source_files("./ip/pkg_siriushdl/hdl/*.vhd",allow_empty=True);
shdl.add_source_files("./ip/cc_pulse_sync/hdl/*.vhd",allow_empty=True);
shdl.add_source_files("./ip/cc_bus_ack_sync/hdl/*.vhd",allow_empty=True);
shdl.add_source_files("./ip/cc_bus_ack_sync/testbench/*.vhd",allow_empty=True);
shdl.add_source_files("./ip/dual_port_memory/hdl/*.vhd",allow_empty=True);
shdl.add_source_files("./ip/dual_port_memory/testbench/*.vhd",allow_empty=True);
sp.tb_dual_port_memory_1_0_setup(shdl)
shdl.add_source_files("./ip/fifo_sync/hdl/*.vhd",allow_empty=True);
shdl.add_source_files("./ip/fifo_sync/testbench/*.vhd",allow_empty=True);
shdl.add_source_files("./ip/fifo_async/hdl/*.vhd",allow_empty=True);
shdl.add_source_files("./ip/fifo_async/testbench/*.vhd",allow_empty=True);

# Round Sat actually has a setup script
shdl.add_source_files("./ip/math_round_sat/hdl/*.vhd",allow_empty=True);
shdl.add_source_files("./ip/math_round_sat/testbench/*.vhd",allow_empty=True);
#import_module("./ip/math_round_sat/testbench/tb_math_round_sat_1_0_setup.py")
#math_round_sat.setup(shdl)
sp.tb_math_round_sat_1_0_setup(shdl)

# Mult
shdl.add_source_files("./ip/math_mult/hdl/*.vhd",allow_empty=True);
shdl.add_source_files("./ip/math_mult/testbench/*.vhd",allow_empty=True);

# Complex mult
shdl.add_source_files("./ip/math_complex_mult/hdl/*.vhd",allow_empty=True);
shdl.add_source_files("./ip/math_complex_mult/testbench/*.vhd",allow_empty=True);
sp.tb_math_complex_mult_1_0_setup(shdl)

# Log10 mult
shdl.add_source_files("./ip/math_log10/hdl/*.vhd",allow_empty=True);
shdl.add_source_files("./ip/math_log10/testbench/*.vhd",allow_empty=True);

# Dual time Multiplex CMult
shdl.add_source_files("./ip/math_complex_mult_altiq_dual/hdl/*.vhd",allow_empty=True);
shdl.add_source_files("./ip/math_complex_mult_altiq_dual/testbench/*.vhd",allow_empty=True);

# AXImm_fpga_version
shdl.add_source_files("./ip/aximm_fpga_version/hdl/*.vhd",allow_empty=True);
shdl.add_source_files("./ip/aximm_fpga_version/testbench/*.vhd",allow_empty=True);


# axi Start packet generator
shdl.add_source_files("./ip/axis_start_packet_generator/hdl/*.vhd",allow_empty=True);
shdl.add_source_files("./ip/axis_start_packet_generator/testbench/*.vhd",allow_empty=True);

# axi Buffer
shdl.add_source_files("./ip/axis_buffer/hdl/*.vhd",allow_empty=True);
shdl.add_source_files("./ip/axis_buffer/testbench/*.vhd",allow_empty=True);
if args.long:
  sp.tb_axis_buffer_1_0_setup(shdl,vu,0)
else:
  sp.tb_axis_buffer_1_0_setup(shdl,vu,1)

# AXI width adapter
shdl.add_source_files("./ip/axis_width_adapter/hdl/*.vhd",allow_empty=True);
shdl.add_source_files("./ip/axis_width_adapter/testbench/*.vhd",allow_empty=True);
sp.tb_axis_width_adapter_1_0_setup(shdl,vu)


# Compile the AXIMM Fifo FPGA to SW block
shdl.add_source_files("./ip/aximm_fifo_fpga_to_sw/hdl/*.vhd",allow_empty=True);
shdl.add_source_files("./ip/aximm_fifo_fpga_to_sw/testbench/*.vhd",allow_empty=True);
sp.tb_aximm_fifo_fpga_to_sw_1_0_setup(shdl)


# compile the dsp_nci_block
shdl.add_source_files("./ip/dsp_nci_spec_analyzer/hdl/*.vhd",allow_empty=True);
shdl.add_source_files("./ip/dsp_nci_spec_analyzer/testbench/*.vhd",allow_empty=True);
if args.long:
  sp.tb_dsp_nci_spec_analyzer_1_0_setup(shdl,0)
else:
  sp.tb_dsp_nci_spec_analyzer_1_0_setup(shdl,1)

# Run vunit function
shdl.add_compile_option("ghdl.a_flags",["-frelaxed","-Wshared"])
shdl.add_compile_option("nvc.a_flags",["--relaxed"])
shdl.set_sim_option("ghdl.elab_flags",["-frelaxed","-Wshared"])
#shdl.set_sim_option("nvc.elab_flags",["--relaxed"])
#shdl.set_sim_option("ghdl.sim_flags",["-frelaxed","-Wshared"])
cgc.add_compile_option("ghdl.a_flags",["-frelaxed","-Wshared","-Whide"])
cgc.add_compile_option("nvc.a_flags",["--relaxed"])

#cgc.set_sim_option("ghdl.elab_flags",["-frelaxed","-Wshared"])
#cgc.set_sim_option("ghdl.sim_flags",["-frelaxed","-Wshared"])

# Don't optimize in GUI mode
shdl.set_sim_option("modelsim.vsim_flags.gui",["-voptargs=+acc"])

vu.set_sim_option("ghdl.sim_flags",["--max-stack-alloc=8192"])
vu.set_compile_option("ghdl.a_flags", ["-frelaxed","-fsynopsys","-fexplicit","-Wno-hide"])
vu.set_sim_option("ghdl.elab_flags", ["-frelaxed","-fsynopsys","-fexplicit","--syn-binding"])

vu.main()
