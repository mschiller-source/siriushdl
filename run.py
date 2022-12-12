from vunit import VUnit

# Create VUnit instance by parsing command line arguments
vu = VUnit.from_argv(compile_builtins=False)
vu.add_vhdl_builtins() 
# Create library 'lib'
lib = vu.add_library("SiriusHDL")

# Add all files ending in .vhd in current working directory to library
lib.add_source_files("*.vhd",allow_empty=True)

# Run vunit function
vu.main()
