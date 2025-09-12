################################################################################
# NRAO ngVLA
################################################################################
# VUnit Testbench setup script for DBE Switch
################################################################################
# Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
# Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
################################################################################
from vunit import VUnit

def tb_packet_filter_1_0_setup(vu_lib):
  testbench=vu_lib.test_bench("tb_packet_filter_1_0")
  numTestCases = 47 # Hard-coded since this testbench requires complex coordinate of test parameters and expectations
  for testCaseId in range(numTestCases):
    testbench.add_config(name=f"test_{testCaseId}",
                         generics=dict(g_test_select=testCaseId))
                                       
def tb_dbe_switch_1_0_setup(lib,ui,root):
    testbench = ui.add_cocotb_testbench(root / "sirius_python/cocotb_dbe_switch_1_0")
    testbench.add_config(name=f"DbeSwitch_64_entries",
                         generics=dict(g_num_streams_log=6))
