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

def tb_math_fft_engine_1_0(lib,ui,root):
    #testbench=ui.test_bench("tb_dbe_input_processor_1_0")
    print(f"tb_math_fft_engine_1_0 Root = {root}")
    testbench = ui.add_cocotb_testbench(root / "sirius_python/cocotb_math_fft_engine_1_0")
    #testbench.set_attribute(".noquestafree","true")  # these tests for have issues in free questa, so only run them in other tools
    testbench.set_attribute(".subbandgen","true")
    
    for fftsize in [1024,8192,16384]:
        c_use_footer = False
        c_do_fft = True
        c_bitrevinput = False
        c_bitrevoutput = False
        c_use_fftshift = False
        c_wb_factor = 32
        testbench.add_config(
            name=f"FFT{fftsize}_test_bitrev_order_wb32",
            generics=dict(g_use_footer=c_use_footer,g_fft_size=fftsize,g_do_fft=c_do_fft,g_use_fftshift=c_use_fftshift,g_bitrev_input=c_bitrevinput,g_bitrevoutput=c_bitrevoutput,g_wb_factor=c_wb_factor))   

        c_do_fft = True
        c_bitrevinput = False
        c_bitrevoutput = True
        c_use_fftshift = True
        c_wb_factor = 32
        testbench.add_config(
            name=f"FFT{fftsize}_test_normal_order_wb32",
            generics=dict(g_use_footer=c_use_footer,g_fft_size=fftsize,g_do_fft=c_do_fft,g_use_fftshift=c_use_fftshift,g_bitrev_input=c_bitrevinput,g_bitrevoutput=c_bitrevoutput,g_wb_factor=c_wb_factor))       

        c_do_fft = False
        c_bitrevinput = False
        c_bitrevoutput = False
        c_use_fftshift = False
        c_wb_factor = 32
        testbench.add_config(
            name=f"IFFT{fftsize}_test_bitrev_order_wb32",
            generics=dict(g_use_footer=c_use_footer,g_fft_size=fftsize,g_do_fft=c_do_fft,g_use_fftshift=c_use_fftshift,g_bitrev_input=c_bitrevinput,g_bitrevoutput=c_bitrevoutput,g_wb_factor=c_wb_factor))      
        c_use_footer = True
        c_do_fft = False
        c_bitrevinput = False
        c_bitrevoutput = True
        c_use_fftshift = True
        c_wb_factor = 32
        testbench.add_config(
            name=f"IFFT{fftsize}_test_normal_order_wb32_wftr",
            generics=dict(g_use_footer=c_use_footer,g_fft_size=fftsize,g_do_fft=c_do_fft,g_use_fftshift=c_use_fftshift,g_bitrev_input=c_bitrevinput,g_bitrevoutput=c_bitrevoutput,g_wb_factor=c_wb_factor))      
    
    c_use_footer = False
    for fftsize in [256,512,1024,8192,16384]:
        c_do_fft = True
        c_bitrevinput = False
        c_bitrevoutput = False #True
        c_use_fftshift = False #True
        c_wb_factor = 16
        testbench.add_config(
            name=f"FFT{fftsize}_test_bitrev_order_wb16",
            generics=dict(g_use_footer=c_use_footer,g_fft_size=fftsize,g_do_fft=c_do_fft,g_use_fftshift=c_use_fftshift,g_bitrev_input=c_bitrevinput,g_bitrevoutput=c_bitrevoutput,g_wb_factor=c_wb_factor))   

        c_do_fft = True
        c_bitrevinput = False
        c_bitrevoutput = True
        c_use_fftshift = True
        c_wb_factor = 16
        testbench.add_config(
            name=f"FFT{fftsize}_test_normal_order_wb16",
            generics=dict(g_use_footer=c_use_footer,g_fft_size=fftsize,g_do_fft=c_do_fft,g_use_fftshift=c_use_fftshift,g_bitrev_input=c_bitrevinput,g_bitrevoutput=c_bitrevoutput,g_wb_factor=c_wb_factor))   
 
        c_do_fft = False
        c_bitrevinput = False
        c_bitrevoutput = False #True
        c_use_fftshift = False #True
        c_wb_factor = 16
        testbench.add_config(
            name=f"IFFT{fftsize}_test_bitrev_order_wb16",
            generics=dict(g_use_footer=c_use_footer,g_fft_size=fftsize,g_do_fft=c_do_fft,g_use_fftshift=c_use_fftshift,g_bitrev_input=c_bitrevinput,g_bitrevoutput=c_bitrevoutput,g_wb_factor=c_wb_factor))   

        c_do_fft = False
        c_bitrevinput = False
        c_bitrevoutput = True
        c_use_fftshift = True
        c_wb_factor = 16
        testbench.add_config(
            name=f"IFFT{fftsize}_test_normal_order_wb16",
            generics=dict(g_use_footer=c_use_footer,g_fft_size=fftsize,g_do_fft=c_do_fft,g_use_fftshift=c_use_fftshift,g_bitrev_input=c_bitrevinput,g_bitrevoutput=c_bitrevoutput,g_wb_factor=c_wb_factor))   
     
    # Applies to every configuration above
    testbench.set_generic("g_twiddle_file_dir", twiddle_file_dir())
