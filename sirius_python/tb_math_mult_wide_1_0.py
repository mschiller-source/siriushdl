#################################################################################
## NRAO ngVLA
## VUnit Python TB setup script
#################################################################################
##
#################################################################################
## Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
## Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
#################################################################################
from vunit import VUnit
import math
import random

def validateConfig(config, stageIndex, aWidth, bWidth, oWidth):
  if(aWidth<config["minAWidth"] or aWidth>config["maxAWidth"]):
    raise Exception("tb_math_mult_wide_1_0.py: Illegal aWidth; minAWidth={}, maxAWidth={}, aWidth={}".format(config["minAWidth"], config["maxAWidth"], aWidth))

  if(bWidth<config["minBWidth"] or bWidth>config["maxBWidth"]):
    raise Exception("tb_math_mult_wide_1_0.py: Illegal bWidth; minBWidth={}, maxBWidth={}, bWidth={}".format(config["minBWidth"], config["maxBWidth"], bWidth))

  if(oWidth<config["minOWidth"][stageIndex] or oWidth>config["maxOWidth"][stageIndex]):
    raise Exception("tb_math_mult_wide_1_0.py: Illegal oWidth; minOWidth={}, maxOWidth={}, oWidth={}".format(config["minOWidth"][stageIndex], config["maxOWidth"][stageIndex], oWidth))

def tb_math_mult_wide_1_0_setup(vu_lib):
  testbench=vu_lib.test_bench("tb_math_mult_wide_1_0")

  # There are 6 different ranges of outputs bits that control the internal configuration of the the wide multiplier.
  # For each of the 6 stage configurations, there are a variety of allowed input/output widths allowed
  # Choose combinations of min/max for each stage configuration
  config = {}

  # Set six limits or number of stages (per the VHDL)
  config["maxStages"] = 6

  # Set size limits for A input (per the VHDL)
  config["maxAWidth"] = 51
  config["minAWidth"] = 1

  # Set size limits for B input (per the VHDL)
  config["maxBWidth"] = 36
  config["minBWidth"] = 1

  # Set size limits for output for the number of stages (per the VHDL)
  config["maxOWidth"] = [17, 18, 34, 35, 52, 87]
  config["minOWidth"] = [2,  18, 19, 35, 36, 53]

  # Test multiple cases for each stage config.
  # For each test case, test with 100,000 random numbers.
  randomChecks = 100000
  # Generate up to 3 random configs for some test cases
  randIterTests = 3
  for stageIndex in range(config["maxStages"]):
    # Max output range for the stage config
    oWidth = config["maxOWidth"][stageIndex]
    
    # If half the max output bits are larger than the maxBWidth input
    # max out the B input and give the rest to the A input
    if(math.floor(float(oWidth/2))>config["maxBWidth"]):
      bWidth = config["maxBWidth"]
    else:
      bWidth = math.floor(float(oWidth/2))

    aWidth = oWidth - bWidth

    validateConfig(config, stageIndex, aWidth, bWidth, oWidth)

    # Additional checks for this particular test case
    if(aWidth+bWidth!=oWidth):
      raise Exception("tb_math_mult_wide_1_0.py: Illegal config for max output test; stage={}, aWidth={}, bWidth={}, oWidth={}".format(stageIndex, aWidth, bWidth, oWidth))

    testbench.add_config(name="Stages_{}_A_{}_B_{}_Out_{}".format(stageIndex+1, aWidth, bWidth, oWidth),
                         generics=dict(g_inputA_width=aWidth, g_inputB_width=bWidth, g_output_width=oWidth, g_number_random_checks=randomChecks))

    # Min output range for the stage config.
    # May not be necessary for all stageIndex since some are only responsible
    # for a single additional output bit which would be tested in the max case.
    # For some stageIndex, min output width is an odd number. Use ceiling/floor to get integer values that add to the in.
    if(config["minOWidth"][stageIndex]!=config["maxOWidth"][stageIndex]):
      oWidth = config["minOWidth"][stageIndex]

      # If half the min output bits are larger than the maxBWidth input
      # max out the B input and give the rest to the A input
      if(math.floor(float(oWidth/2))>config["maxBWidth"]):
        bWidth = config["maxBWidth"]
      else:
        bWidth = math.floor(float(oWidth/2))

      aWidth = oWidth - bWidth

      validateConfig(config, stageIndex, aWidth, bWidth, oWidth)

      # Additional checks for this particular test case
      if(aWidth+bWidth!=oWidth):
        raise Exception("tb_math_mult_wide_1_0.py: Illegal config for min output test; stageIndex={}, aWidth={}, bWidth={}, oWidth={}".format(stageIndex, aWidth, bWidth, oWidth))

      testbench.add_config(name="Stages_{}_A_{}_B_{}_Out_{}".format(stageIndex+1, aWidth, bWidth, oWidth),\
                           generics=dict(g_inputA_width=aWidth, g_inputB_width=bWidth, g_output_width=oWidth, g_number_random_checks=randomChecks))

    # The mod 2**g_output_width operation happens when the g_output_width is less than g_inputA_width + g_inputB_width
    # Set the config using g_inputA_width + g_inputB_width = maxOWidth and choose an oWidth on the range [minOWidth+1,maxOWidth-1]
    # For some stageIndex with a max output width that is an odd number use ceiling/floor to get integer values that add to the max
    # If half the min output bits are larger than the maxBWidth input
    # max out the B input and give the rest to the A input

    if(math.floor(float(config["maxOWidth"][stageIndex]/2))>config["maxBWidth"]):
      bWidth = config["maxBWidth"]
    else:
      bWidth = math.floor(float(config["maxOWidth"][stageIndex]/2))

    aWidth = config["maxOWidth"][stageIndex] - bWidth

    oWidthRange = range(config["minOWidth"][stageIndex]+1,config["maxOWidth"][stageIndex])
    oWidthList = random.sample(oWidthRange,min(randIterTests, len(oWidthRange)))

    # Additional checks for this particular test case
    if(aWidth+bWidth!=config["maxOWidth"][stageIndex]):
      raise Exception("tb_math_mult_wide_1_0.py: Illegal config for random mod 2**g_ouput_width tests; stage={}, aWidth={}, bWidth={}, oWidth={}".format(stageIndex, aWidth, bWidth, oWidth))

    for oWidth in oWidthList:
      validateConfig(config, stageIndex, aWidth, bWidth, oWidth)
      testbench.add_config(name="Stages_{}_A_{}_B_{}_Out_{}".format(stageIndex+1, aWidth, bWidth, oWidth),\
                           generics=dict(g_inputA_width=aWidth, g_inputB_width=bWidth, g_output_width=oWidth, g_number_random_checks=randomChecks))

    # Test that having more output bits than g_inputA_width + g_inputB_width doesn't impact that results
    # Set the config using random oWidths on the range [minOWidth+4,maxOWidth] (minOWidth+4 guarantees that there are enough bits left such that aWidth+bWidth<oWidth).
    # Select random number of extra pad bits in the output
    # Set bWidth as oWidth - aWidth - 1 such that aWidth + bWidth < oWidth and is always in the range for the stageIndex config.
    oWidthRange = range(config["minOWidth"][stageIndex]+4,config["maxOWidth"][stageIndex]+1)
    oWidthList = random.sample(oWidthRange,min(randIterTests,len(oWidthRange)))
    for oWidth in oWidthList:
      randDelta = random.randint(1, oWidth-2)
      maxABSum = oWidth - randDelta

      # If half the AB input bits sum is larger than the maxBWidth input
      # max out the B input and give the rest to the A input
      if(math.floor(float(maxABSum/2))>config["maxBWidth"]):
        bWidth = config["maxBWidth"]
      else:
        bWidth = math.floor(float(maxABSum/2))
      aWidth = maxABSum - bWidth

      validateConfig(config, stageIndex, aWidth, bWidth, oWidth)

      # Additional checks for this particular test case
      if(aWidth+bWidth>=oWidth):
        raise Exception("tb_math_mult_wide_1_0.py: Illegal config for for small input tests; stageIndex={}, aWidth={}, bWidth={}, oWidth={}".format(stageIndex, aWidth, bWidth, oWidth))

      testbench.add_config(name="Stages_{}_A_{}_B_{}_Out_{}".format(stageIndex+1, aWidth, bWidth, oWidth),\
                           generics=dict(g_inputA_width=aWidth, g_inputB_width=bWidth, g_output_width=oWidth, g_number_random_checks=randomChecks))
