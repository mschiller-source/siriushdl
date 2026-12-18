#--------------------------------------------------------------------------------
#--
#-- Unit name:  tb_dbe_subband_generator_demo_1_0.py
#-- Created by: Matthew Schiller
#-- Created on: Jan 10, 2025
#-- Description: Vunit Testbench for dbe_subband_generator_demo
#
#--------------------------------------------------------------------------------
#--Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
#-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
#--------------------------------------------------------------------------------
from sirius_python.math_fft_engine_1_0 import twiddle_file_dir
from vunit import VUnit, VUnitCLI
from vunit.sim_if.factory import SIMULATOR_FACTORY

def tb_dbe_subband_generator_demo_1_0(lib,ui,root):
    #testbench=ui.test_bench("tb_dbe_input_processor_1_0")
    print(f"Root = {root}")
    testbench = ui.add_cocotb_testbench(root / "sirius_python/cocotb_dbe_subband_generator_demo_1_0")

    testbench.add_config(
        name=f"FFT8192",
        generics=dict(g_fft_size=8192,g_ifft_size=512))
    testbench.add_config(
        name=f"FFT16384",
        generics=dict(g_fft_size=16384,g_ifft_size=1024))
    # Applies to every configuration above
    testbench.set_generic("g_twiddle_file_dir", twiddle_file_dir())
