# cocotb_jesd_ti_jmode30_1_0.py (extended)
import cocotb
from vcst.utils import set_top_level
from cocotb.result import TestSuccess, TestFailure
from cocotb.triggers import FallingEdge, RisingEdge,Timer
from cocotb.clock import Clock
from cocotbext.axi import AxiLiteBus, AxiLiteMaster
import os
import numpy as np
import math

async def reset_dut(resetsig,clksig,duration_ns):
    resetsig._log.debug("Reset Asserted")
    resetsig.value = 1;
    await Timer(duration_ns, units="ns")
    await RisingEdge(clksig)
    resetsig.value = 0;
    resetsig._log.debug("Reset complete")

        
async def gen_jesd_data(adc_data_to_transmit,sig_data_from_phy,sig_data_from_phy_valid,dut_phy_clk,dut_phy_reset,lane_delta):
    sig_data_from_phy.value = 0
    sig_data_from_phy_valid.value = 0
    await RisingEdge(dut_phy_reset)
    await RisingEdge(dut_phy_clk)


    
    #for n in range(0,adc_data_to_transmit.shape[0]):

@cocotb.test()
async def jesd_test(dut):

    axil_master = AxiLiteMaster(AxiLiteBus.from_prefix(dut, "aximm"), dut.aximm_clk, dut.i_aximm_reset)
    cocotb.start_soon(reset_dut(dut.i_aximm_reset,dut.aximm_clk, 500))
    cocotb.start_soon(reset_dut(dut.i_phy_clk_reset,dut.phy_clk, 1000))
    cocotb.start_soon(reset_dut(dut.i_jesd_reset,dut.j204_rx_clk, 1500))
    await Timer(200, units="ns")
    print(f"AXIMM Reset = {dut.i_aximm_reset.value}")
    print(f"Phy Reset = {dut.i_phy_clk_reset.value}")
    print(f"JESD Reset = {dut.i_jesd_reset.value}")
    await FallingEdge(dut.i_jesd_reset)
    await Timer(1500, units="ns")
    print(f"AXIMM Reset = {dut.i_aximm_reset.value}")
    print(f"Phy Reset = {dut.i_phy_clk_reset.value}")
    print(f"JESD Reset = {dut.i_jesd_reset.value}")
    print(f"JESD Control Address = {dut.ctb_JESD_TI_JMODE30_JESDCONTROL_ADDR.value}")
    axi_temp_data = await axil_master.read(dut.ctb_JESD_TI_JMODE30_JESDCONTROL_ADDR.value, 4)
    print(f"JESD Control Address = {dut.ctb_JESD_TI_JMODE30_JESDCONTROL_ADDR.value}  Data = {axi_temp_data}")
    await Timer(500, units="ns")
    #raise TestFailure(f"Counter value did not reset to 0.")
    raise TestSuccess("Test passed.")

set_top_level("tb_jesd_ti_jmode30_cocotb_1_0", "entity", "siriushdl")


