#--------------------------------------------------------------------------------
#--
#-- Unit name:  tb_aximm_datacollector_ddr_1_0.py
#-- Created by: Matthew Schiller
#-- Description: Vunit Testbench for datacollector
#
#--------------------------------------------------------------------------------
#--Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
#-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
#--------------------------------------------------------------------------------
from vunit import VUnit, VUnitCLI
from vunit.sim_if.factory import SIMULATOR_FACTORY

def tb_aximm_datacollector_ddr_1_0(lib,ui,root):
    #testbench=ui.test_bench("tb_dbe_input_processor_1_0")
    print(f"Root = {root}")
    testbench = ui.add_cocotb_testbench(root / "sirius_python/cocotb_aximm_datacollector_ddr_1_0")
    #testbench.set_attribute(".noghdl","true")  # these tests for somereason take for freaking ever in GHDL don't do it!
    # These pass with the free Questa (Altera Starter) since run.py turned the three step flow off for
    # mixed language runs, so they no longer have the .noquestafree attribute
    testbench.set_attribute(".licquestaonly","true")
    #testbench.add_config(name="samp_delay0",generics=dict(g_d_sample_delay=0))
    #testbench.add_config(name="samp_delay8",generics=dict(g_d_sample_delay=8))
    #testbench.add_config(name="samp_delay24",generics=dict(g_d_sample_delay=24))