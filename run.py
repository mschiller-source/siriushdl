from vunit import VUnit

# Create VUnit instance by parsing command line arguments
vu = VUnit.from_argv(compile_builtins=False)

vu.add_vhdl_builtins() 
vu.add_random()
# Create library 'lib'
cgc = vu.add_library("cern_general_cores")

# Add files from cern general cores
cgc.add_source_files("./external_ip/cern_general_cores/*.vhd",allow_empty=True)


shdl = vu.add_library("siriushdl")
shdl.add_source_files("./ip/pkg_siriushdl/hdl/*.vhd",allow_empty=True);
shdl.add_source_files("./ip/cc_pulse_sync/hdl/*.vhd",allow_empty=True);
shdl.add_source_files("./ip/cc_bus_ack_sync/hdl/*.vhd",allow_empty=True);
shdl.add_source_files("./ip/cc_bus_ack_sync/testbench/*.vhd",allow_empty=True);

# Run vunit function
vu.add_compile_option("ghdl.a_flags",["-frelaxed"])
vu.main()
