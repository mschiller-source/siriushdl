#################################################################################
## NRAO ngVLA
#################################################################################
## cocotb + VUnit Testbench setup script for dbe_subband_generator_nco_1_0
#################################################################################
## Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
## Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
#################################################################################
def tb_dbe_subband_generator_nco_1_0(lib,ui,root):
    print(f"Root = {root}")
    testbench = ui.add_cocotb_testbench(root / "sirius_python/cocotb_dbe_subband_generator_nco_1_0")

