#--------------------------------------------------------------------------------
#--
#-- Unit name:  tb_math_round_sat_1_0.py
#-- Created by: Matthew Schiller
#-- Description: Vunit Testbench for Round Sat
#
#--------------------------------------------------------------------------------
#--Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
#-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
#--------------------------------------------------------------------------------
from vunit import VUnit
def tb_math_round_sat_1_0_setup(ui):
  testbench=ui.test_bench("tb_math_round_sat_1_0")
  testbench.add_config(name="InputIntFracLargerSatRound",generics=dict(g_input_int_width=7,g_input_frac_width=8,g_output_int_width=5,g_output_frac_width=4,g_do_saturate=True,g_do_rounding=True))
  testbench.add_config(name="InputIntFracLargerNoSatNoRound",generics=dict(g_input_int_width=7,g_input_frac_width=8,g_output_int_width=5,g_output_frac_width=4,g_do_saturate=False,g_do_rounding=False))
  testbench.add_config(name="InputIntFracLargerNoSatRound",generics=dict(g_input_int_width=7,g_input_frac_width=8,g_output_int_width=5,g_output_frac_width=4,g_do_saturate=False,g_do_rounding=True))
  testbench.add_config(name="InputIntFracLargerSatNoRound",generics=dict(g_input_int_width=7,g_input_frac_width=8,g_output_int_width=5,g_output_frac_width=4,g_do_saturate=True,g_do_rounding=False))
  testbench.add_config(name="InputIntFracSmallerSatRound",generics=dict(g_input_int_width=5,g_input_frac_width=4,g_output_int_width=7,g_output_frac_width=8,g_do_saturate=True,g_do_rounding=True))
  testbench.add_config(name="InputIntLargerFracSmallerSatRound",generics=dict(g_input_int_width=15,g_input_frac_width=4,g_output_int_width=7,g_output_frac_width=8,g_do_saturate=True,g_do_rounding=True))
  testbench.add_config(name="InputIntSmallerFracLargerSatRound",generics=dict(g_input_int_width=5,g_input_frac_width=16,g_output_int_width=7,g_output_frac_width=8,g_do_saturate=True,g_do_rounding=True))
  
