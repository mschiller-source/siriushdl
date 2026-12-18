#--------------------------------------------------------------------------------
#--
#-- Unit name:  tb_dbe_subband_generator_scheduler_1_0.py
#-- Created by: Matthew Schiller
#-- Created on: Jan 10, 2025
#-- Description: Vunit Testbench for sg_scheduler
#
#--------------------------------------------------------------------------------
#--Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
#-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
#--------------------------------------------------------------------------------
from sirius_python.math_fft_engine_1_0 import twiddle_file_dir
from vunit import VUnit, VUnitCLI
from vunit.sim_if.factory import SIMULATOR_FACTORY

def tb_math_casper_wb_fft_dbe_axi_2_0(lib,ui,root):
    #testbench=ui.test_bench("tb_dbe_input_processor_1_0")
    print(f"tb_math_casper_wb_fft_dbe_axi_2_0 Root = {root}")
    testbench = ui.add_cocotb_testbench(root / "sirius_python/cocotb_math_casper_wb_fft_dbe_axi_2_0")
    #testbench.set_attribute(".noquestafree","true")  # these tests for have issues in free questa, so only run them in other tools
    testbench.set_attribute(".subbandgen","true")

    c_do_fft = True
    c_bitrevoutput = True

    testbench.add_config(
        name=f"FFT_test_normal_order",
        generics=dict(g_do_fft=c_do_fft,g_bitrevoutput=c_bitrevoutput))
    
    #c_do_fft = True
    #c_bitrevoutput = False    
    #testbench.add_config(
    #    name=f"FFT_test_bitrev_order",
    #    generics=dict(g_do_fft=c_do_fft,g_bitrevoutput=c_bitrevoutput))       

    c_do_fft = False
    c_bitrevoutput = True    
    testbench.add_config(
        name=f"IFFT_test_normal_order",
        generics=dict(g_do_fft=c_do_fft,g_bitrevoutput=c_bitrevoutput))       

    #c_do_fft = False
    #c_bitrevoutput = False    
    #testbench.add_config(
    #    name=f"IFFT_test_bitrev_order",
    #    generics=dict(g_do_fft=c_do_fft,g_bitrevoutput=c_bitrevoutput))     
    # Applies to every configuration above
    testbench.set_generic("g_twiddle_file_dir", twiddle_file_dir())
