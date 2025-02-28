#--------------------------------------------------------------------------------
#--
#-- Unit name:  tb_dbe_subband_generator_overlap_buffer_1_0.py
#-- Created by: Matthew Schiller
#-- Created on: Jan 2, 2025
#-- Description: Vunit Testbench for sg_overlap_buffer
#
#--------------------------------------------------------------------------------
#--Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
#-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
#--------------------------------------------------------------------------------
from vunit import VUnit, VUnitCLI
from vunit.sim_if.factory import SIMULATOR_FACTORY

def tb_dbe_subband_generator_overlap_buffer_1_0(lib,ui,root):
    #testbench=ui.test_bench("tb_dbe_input_processor_1_0")
    print(f"Root = {root}")
    testbench = ui.add_cocotb_testbench(root / "sirius_python/cocotb_dbe_subband_generator_overlap_buffer_1_0")
    testbench.set_attribute(".noquestafree","true")  # these tests for have issues in free questa, so only run them in other tools
    testbench.set_attribute(".licquestaonly","true")

