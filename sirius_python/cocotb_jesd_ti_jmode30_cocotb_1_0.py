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
import jesd_mode30_bfm_1_0 as jesd_bfm


async def reset_dut(resetsig,clksig,duration_ns):
    resetsig._log.debug("Reset Asserted")
    resetsig.value = 1;
    await Timer(duration_ns, units="ns")
    await RisingEdge(clksig)
    resetsig.value = 0;
    resetsig._log.debug("Reset complete")

        
async def gen_jesd_data(lane0,lane1,lane2,lane3,lane4,lane5,lane6,lane7,adc_data_to_transmit,sig_data_from_phy,sig_data_from_phy_valid,dut_phy_clk,dut_phy_reset,lane_delta):
    # LaneN = Object of JESD lane using "jesd_mode30_bfm" jesd_mode30_lane_class
    # adc_data_to_transmit = 12-bit samples to transmit
    # Lane Delta should be length 8 list of python ints
    # each int indicates the shift in samples between lanes
    # if int<0 zeros will be inserted into a lane
    # if int>0 bits will be skipped from a lanes data at startup

    # 
    # This function divides data into lanes as it's first action
    # as per Table 7-26 in the ADC12DJ5200RF datasheet which should correpond with JMODE30
    # (There appeares to be a typo in the datasheet as Table 7-27 is 16 lanes when JMODE30 is supposed to be 8)
    adc_data_to_transmit_lane0 = lane0.jesd_adcdata_to_66(adc_data_to_transmit[0::8],lane_delta[0])
    adc_data_to_transmit_lane1 = lane1.jesd_adcdata_to_66(adc_data_to_transmit[2::8],lane_delta[1])
    adc_data_to_transmit_lane2 = lane2.jesd_adcdata_to_66(adc_data_to_transmit[4::8],lane_delta[2])
    adc_data_to_transmit_lane3 = lane3.jesd_adcdata_to_66(adc_data_to_transmit[6::8],lane_delta[3])
    adc_data_to_transmit_lane4 = lane4.jesd_adcdata_to_66(adc_data_to_transmit[1::8],lane_delta[4])
    adc_data_to_transmit_lane5 = lane5.jesd_adcdata_to_66(adc_data_to_transmit[3::8],lane_delta[5])
    adc_data_to_transmit_lane6 = lane6.jesd_adcdata_to_66(adc_data_to_transmit[5::8],lane_delta[6])
    adc_data_to_transmit_lane7 = lane7.jesd_adcdata_to_66(adc_data_to_transmit[7::8],lane_delta[7])

    # When we form data:

    # Lane 0 is bits 31:0
    # Lane 1 is bits 63:32
    # Lane 2 is bits 95:64
    # etc
    # Within the 32bits, the first bit transmitted will be bit 31,63,95 etc.
    # to accomplish this a helper function from the class will be used.


    # The hard thing to do is we need to convert 66 bit lane data into 32-bit samples

    
    

    sig_data_from_phy.value = 0
    sig_data_from_phy_valid.value = 0
    await RisingEdge(dut_phy_reset)
    await RisingEdge(dut_phy_clk)


    
    #for n in range(0,adc_data_to_transmit.shape[0]):

@cocotb.test()
async def jesd_test(dut):
    lane0 = jesd_bfm.jesd_mode30_lane_class()
    lane1 = jesd_bfm.jesd_mode30_lane_class()
    lane2 = jesd_bfm.jesd_mode30_lane_class()
    lane3 = jesd_bfm.jesd_mode30_lane_class()
    lane4 = jesd_bfm.jesd_mode30_lane_class()
    lane5 = jesd_bfm.jesd_mode30_lane_class()
    lane6 = jesd_bfm.jesd_mode30_lane_class()
    lane7 = jesd_bfm.jesd_mode30_lane_class()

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


