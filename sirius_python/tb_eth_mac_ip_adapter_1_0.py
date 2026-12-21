################################################################################
# NRAO ngVLA
################################################################################
# cocotb+VUnit Testbench setup script for the Ethernet MAC IP adapter
################################################################################
# Copyright (C) 2026 Associated Universities, Inc. Washington DC, USA.
# Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
################################################################################

def tb_eth_mac_ip_adapter_1_0_setup(lib, ui, root):
    testbench = ui.add_cocotb_testbench(root / "sirius_python/cocotb_eth_mac_ip_adapter_1_0")
    # With the simple model of the MAC in the testbench, not the encrypted IP of the vendor
    for name, regs in (("no_regs", False), ("regs", True)):
        testbench.add_config(name=f"EthMacIpAdapter_{name}",
                             generics={"seg_bus_width": 1024,
                                       "num_segs": 16,
                                       "use_external_ip": False,
                                       "g_tx_seg_bus_if_regs": regs,
                                       "g_rx_seg_bus_if_regs": regs})
