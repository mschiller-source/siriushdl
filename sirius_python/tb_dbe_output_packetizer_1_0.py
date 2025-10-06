################################################################################
# NRAO ngVLA
################################################################################
# cocotb+VUnit Testbench setup script for DBE Output Packetizer
################################################################################
# Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
# Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
################################################################################
from vunit import VUnit

def tb_dbe_output_packetizer_1_0_setup(lib,ui,root):
    testbench = ui.add_cocotb_testbench(root / "sirius_python/cocotb_dbe_output_packetizer_1_0")
    testbench.add_config(name=f"DbeOutputPacketizer_64_streams",
                         generics={"g_num_streams_log":6})
