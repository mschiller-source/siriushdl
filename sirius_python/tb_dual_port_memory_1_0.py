#--------------------------------------------------------------------------------
#--
#-- Unit name:  tb_dual_port_memory_1_0.py
#-- Created by: Matthew Schiller
#-- Description: Vunit Testbench for dual port memory
#
#--------------------------------------------------------------------------------
#--Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
#-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
#--------------------------------------------------------------------------------
from vunit import VUnit
def tb_dual_port_memory_1_0_setup(ui):
  testbench=ui.test_bench("tb_dual_port_memory_1_0")
  testbench.add_config(name="DualClock",generics=dict(g_dual_clock=True))
  testbench.add_config(name="SingleClock",generics=dict(g_dual_clock=False))
