#--------------------------------------------------------------------------------
#--
#-- Unit name:  tb_dbe_proto_top_1_0.py
#-- Created by: Matthew Schiller
#-- Description: Vunit Testbench for dbe proto top
#
#--------------------------------------------------------------------------------
#--Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
#-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
#--------------------------------------------------------------------------------
from vunit import VUnit, VUnitCLI
from vunit.sim_if.factory import SIMULATOR_FACTORY
from sirius_python.math_fft_engine_1_0 import twiddle_file_dir

def tb_dbe_proto_top_setup_1_0(lib,ui,root):
    #testbench=ui.test_bench("tb_dbe_input_processor_1_0")
    print(f"Root = {root}")
    testbench = ui.add_cocotb_testbench(root / "sirius_python/cocotb_dbe_proto_top_1_0")
    testbench.set_attribute(".noquestafree","true")  # these tests for have issues in free questa, so only run them in other tools
    testbench.set_attribute(".licquestaonly","true")
    testbench.set_attribute(".dbe_top","true")
    testbench.add_config(name="ShortPPS",generics={
        "g_pps_clock_hz": 5000,
        "g_twiddle_file_dir": twiddle_file_dir(),
        # an absolute path, simulators do not all start in the same directory
        "g_build_rom_filename": str(root / "ip/aximm_fpga_version/testbench/dpram_init.txt")})