#--------------------------------------------------------------------------------
#--
#-- Unit name:  tb_math_complex_mult_1_0.py
#-- Created by: Matthew Schiller
#-- Description: Vunit Testbench for Complex multiplier
#
#--------------------------------------------------------------------------------
#--Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
#-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
#--------------------------------------------------------------------------------
from vunit import VUnit
def tb_math_complex_mult_1_0_setup(ui):
  testbench=ui.test_bench("tb_math_complex_mult_1_0")
  testbench.add_config(name="NoConjB",generics=dict(g_conjB=False,g_number_random_checks=1000))
  testbench.add_config(name="ConjB",generics=dict(g_conjB=True,g_number_random_checks=1000))
  
