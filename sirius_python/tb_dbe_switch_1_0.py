################################################################################
# NRAO ngVLA
################################################################################
# VUnit Testbench setup script for DBE Switch
################################################################################
# Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
# Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
################################################################################
from vunit import VUnit
import random

def tb_packet_filter_1_0_setup(vu_lib):
  testbench=vu_lib.test_bench("tb_packet_filter_1_0")
  numTestCases = 47 # Hard-coded since this testbench requires complex coordinate of test parameters and expectations
  for testCaseId in range(numTestCases):
    testbench.add_config(name=f"test_{testCaseId}",
                         generics=dict(g_test_select=testCaseId))
                                       
def tb_dbe_switch_1_0_setup(lib,ui,root):
    testbench = ui.add_cocotb_testbench(root / "sirius_python/cocotb_dbe_switch_1_0")

    #######################
    # 1:1
    #######################
    # Choose random destinations
    egrPortOptions = [0, 1, 2, 3]
    ingPortDests = random.sample(egrPortOptions, k=4) # sample --> 4 unique destinations

    # Generate generics and create test case
    portMapping = f"b\"{ingPortDests[3]:02b}{ingPortDests[2]:02b}{ingPortDests[1]:02b}{ingPortDests[0]:02b}\""
    allowIng     = "b\"1111\""
    allowHairpin = "b\"1111\""
    allowEgr     = "b\"1111\""
    testbench.add_config(name=f"DbeSwitch_1:1",
                         generics={"g_port_mapping":portMapping,
                                   "g_allow_ing":allowIng,
                                   "g_allow_hairpin":allowHairpin,
                                   "g_allow_egr":allowEgr,
                                   "g_num_streams_log":6})

    #######################
    # 2:1
    #######################
    # Choose random port order
    ingPortOptions = [0, 1, 2, 3]
    randIngPorts = random.sample(ingPortOptions,4)

    # Choose random destinations
    ingPortDests = [0] * 4
    egrPortOptions = [0, 1, 2, 3]

    # Random Dest 0
    dest = random.choice(egrPortOptions)
    egrPortOptions.pop(egrPortOptions.index(dest))
    ingPortDests[randIngPorts[0]] = dest
    ingPortDests[randIngPorts[1]] = dest

    # Random Dest 1
    dest = random.choice(egrPortOptions)
    egrPortOptions.pop(egrPortOptions.index(dest))
    ingPortDests[randIngPorts[2]] = dest
    ingPortDests[randIngPorts[3]] = dest

    # Generate generics and create test case
    portMapping = f"b\"{ingPortDests[3]:02b}{ingPortDests[2]:02b}{ingPortDests[1]:02b}{ingPortDests[0]:02b}\""
    allowIng     = "b\"1111\""
    allowHairpin = "b\"1111\""
    allowEgr     = "b\"1111\""
    testbench.add_config(name=f"DbeSwitch_2:1",
                         generics={"g_port_mapping":portMapping,
                                   "g_allow_ing":allowIng,
                                   "g_allow_hairpin":allowHairpin,
                                   "g_allow_egr":allowEgr,
                                   "g_num_streams_log":6})

    #######################
    # 3:1
    #######################
    allowIng     = "b\"1111\""
    allowHairpin = "b\"1111\""
    allowEgr     = "b\"1111\""

    # Choose random port order
    ingPortOptions = [0, 1, 2, 3]
    randIngPorts = random.sample(ingPortOptions,4)

    # Choose random destinations
    ingPortDests = [0] * 4
    egrPortOptions = [0, 1, 2, 3]

    # Random Dest 0
    dest = random.choice(egrPortOptions)
    egrPortOptions.pop(egrPortOptions.index(dest))
    ingPortDests[randIngPorts[0]] = dest
    ingPortDests[randIngPorts[1]] = dest
    ingPortDests[randIngPorts[2]] = dest

    # Random Dest 1
    dest = random.choice(egrPortOptions)
    egrPortOptions.pop(egrPortOptions.index(dest))
    ingPortDests[randIngPorts[3]] = dest

    # Generate generics and create test case
    portMapping = f"b\"{ingPortDests[3]:02b}{ingPortDests[2]:02b}{ingPortDests[1]:02b}{ingPortDests[0]:02b}\""
    testbench.add_config(name=f"DbeSwitch_3:1",
                         generics={"g_port_mapping":portMapping,
                                   "g_allow_ing":allowIng,
                                   "g_allow_hairpin":allowHairpin,
                                   "g_allow_egr":allowEgr,
                                   "g_num_streams_log":6})

    #######################
    # 4:1
    #######################

    # Choose random port order
    ingPortOptions = [0, 1, 2, 3]
    randIngPorts = random.sample(ingPortOptions,4)

    # Choose random destinations
    ingPortDests = [0] * 4
    egrPortOptions = [0, 1, 2, 3]

    # Random Dest 0
    dest = random.choice(egrPortOptions)
    egrPortOptions.pop(egrPortOptions.index(dest))
    ingPortDests[randIngPorts[0]] = dest
    ingPortDests[randIngPorts[1]] = dest
    ingPortDests[randIngPorts[2]] = dest
    ingPortDests[randIngPorts[3]] = dest

    # Generate generics and create test case
    portMapping = f"b\"{ingPortDests[3]:02b}{ingPortDests[2]:02b}{ingPortDests[1]:02b}{ingPortDests[0]:02b}\""
    allowIng     = "b\"1111\""
    allowHairpin = "b\"1111\""
    allowEgr     = "b\"1111\""
    testbench.add_config(name=f"DbeSwitch_4:1",
                         generics={"g_port_mapping":portMapping,
                                   "g_allow_ing":allowIng,
                                   "g_allow_hairpin":allowHairpin,
                                   "g_allow_egr":allowEgr,
                                   "g_num_streams_log":6})

    #######################
    # Real application
    #######################
    # Port 0 - Eth MAC 0 (Ing/Egr)
    # Port 1 - Eth MAC 1 (Ing/Egr)
    # Port 2 - Gen 0 (Ing only)
    # Port 3 - Gen 1 (Ing only)
    egrPortOptions = [0, 1]
    ingPortDests = random.choices(egrPortOptions, k=4) # choices --> 4 destinations using replacement

    # Generate generics and create test case
    portMapping = f"b\"{ingPortDests[3]:02b}{ingPortDests[2]:02b}{ingPortDests[1]:02b}{ingPortDests[0]:02b}\""
    allowIng     = "b\"1111\""
    allowHairpin = "b\"0000\""
    allowEgr     = "b\"0011\""
    testbench.add_config(name=f"DbeSwitch_real_config",
                         generics={"g_port_mapping":portMapping,
                                   "g_allow_ing":allowIng,
                                   "g_allow_hairpin":allowHairpin,
                                   "g_allow_egr":allowEgr,
                                   "g_num_streams_log":6})

    #######################
    # Anti-hairpin LU drops
    #######################
    # Choose random destinations
    egrPortOptions = [0, 1, 2, 3]
    ingPortDests = random.choices(egrPortOptions, k=4) # choices --> 4 destinations using replacement

    # Generate generics and create test case
    portMapping = f"b\"{ingPortDests[3]:02b}{ingPortDests[2]:02b}{ingPortDests[1]:02b}{ingPortDests[0]:02b}\""
    allowIng     = "b\"1111\""
    allowHairpin = "b\"0000\""
    allowEgr     = "b\"1111\""
    testbench.add_config(name=f"DbeSwitch_ing_drops_no_hairpin",
                         generics={"g_port_mapping":portMapping,
                                   "g_allow_ing":allowIng,
                                   "g_allow_hairpin":allowHairpin,
                                   "g_allow_egr":allowEgr,
                                   "g_num_streams_log":6})

    #######################
    # LU drops due to no egress
    #######################
    # Choose random destinations
    egrPortOptions = [0, 1, 2, 3]
    ingPortDests = random.choices(egrPortOptions, k=4) # choices --> 4 destinations using replacement

    # Generate generics and create test case
    portMapping = f"b\"{ingPortDests[3]:02b}{ingPortDests[2]:02b}{ingPortDests[1]:02b}{ingPortDests[0]:02b}\""
    allowIng     = "b\"1111\""
    allowHairpin = "b\"1111\""
    allowEgr     = "b\"0000\""
    testbench.add_config(name=f"DbeSwitch_ing_drops_no_egr",
                         generics={"g_port_mapping":portMapping,
                                   "g_allow_ing":allowIng,
                                   "g_allow_hairpin":allowHairpin,
                                   "g_allow_egr":allowEgr,
                                   "g_num_streams_log":6})
