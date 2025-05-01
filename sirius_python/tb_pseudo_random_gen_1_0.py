#################################################################################
## NRAO ngVLA
#################################################################################
## VUnit Testbench setup script for pseudo_random_gen_1_0
#################################################################################
## Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
## Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
#################################################################################
from vunit import VUnit
import random

def tb_pseudo_random_gen_1_0_setup(vu_lib):
  testbench=vu_lib.test_bench("tb_pseudo_random_gen_1_0")

  # For each polynomial, there are 4 patterns of requesting output data which yields 4 test cases per configuration
  # To manage test time select only up to 5 output cases limited by the degree of the polynomial
  maxOutputCases = 5
  for testCaseId in range(4):
    #####################
    # X^5 + X^2 + 1
    #####################
    poly = 2**5 + 2**2 + 1
    polyDegree = 5
    outputCases = min(polyDegree,maxOutputCases)
    for outputIndex in range(outputCases):
      randInitState = random.randint(1,(2**polyDegree)-1)
      outputBits = polyDegree - outputIndex

      # GHDL has trouble with SLV generics
      # Specify the polynomial and initial states as integers (which are converted to SLVs internal to the testbench)
      testbench.add_config(name="poly_x5_x2_1_out{}_test{}".format(outputBits, testCaseId),
                           generics=dict(g_poly=poly,
                                         g_init_state=randInitState,
                                         g_poly_degree=polyDegree,
                                         g_output_bits=outputBits,
                                         g_test_id=testCaseId))

    #####################
    # X^17 + X^3 + 1
    #####################
    poly = 2**17 + 2**3 + 1
    polyDegree = 17
    outputCases = min(polyDegree,maxOutputCases)
    for outputIndex in range(outputCases):
      randInitState = random.randint(1,(2**polyDegree)-1)
      outputBits = polyDegree - outputIndex
      testbench.add_config(name="poly_x17_x3_1_out{}_test{}".format(outputBits, testCaseId),
                           generics=dict(g_poly=poly,
                                         g_init_state=randInitState,
                                         g_poly_degree=polyDegree,
                                         g_output_bits=outputBits,
                                         g_test_id=testCaseId))
