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

def data_available_multi_lane(multilane_obj):
    dataavailable = True
    for lane in multilane_obj:
        dataavailable = dataavailable and lane.lane_data_available()
    return dataavailable

async def gen_jesd_data(multilane_obj,sig_data_from_phy,sig_data_from_phy_valid,sig_sys_ref,dut_phy_clk,dut_phy_reset):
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



    sig_data_from_phy.value = 0
    sig_data_from_phy_valid.value = 0
    sig_sys_ref.value = 0
    print("Gen_jesd_data: Waiting for reset")
    sig_data_from_phy._log.debug("gen_jesd_data: Waiting for Reset!")
    #await RisingEdge(dut_phy_reset)
    await RisingEdge(dut_phy_clk)
    await FallingEdge(dut_phy_reset)
    await Timer(15000, units="ns")
    await RisingEdge(dut_phy_clk)
    await RisingEdge(dut_phy_clk)
    await RisingEdge(dut_phy_clk)

    # Now we should be able to use a while loop to pop 32 bit values off the data
    # When we form data:

    # Lane 0 is bits 31:0
    # Lane 1 is bits 63:32
    # Lane 2 is bits 95:64
    # etc
    # Within the 32bits, the first bit transmitted will be bit 31,63,95 etc.
    # to accomplish this a helper function from the class will be used.
    sig_data_from_phy._log.debug("gen_jesd_data: Sending Data on all lanes!")
    print("Gen_jesd_data: Sending Data")
    sysref_cnt = 0
    while data_available_multi_lane(multilane_obj):
        temp = 0
        if sysref_cnt<32:
            sig_sys_ref.value = 1
        else:
            sig_sys_ref.value = 0
        if sysref_cnt==65:  # normally sysref is every 32*66 bits, but because we are operating with a 32-bit word, this occurs every 66 words, While it's okay for sysref to be continous it need not be in real hardware
            sysref_cnt = 0
        else:
            sysref_cnt = sysref_cnt + 1
        for lidx in range(len(multilane_obj)):
            temp = temp + (multilane_obj[lidx].get32_int()) * (2**(32*lidx))
        sig_data_from_phy.value = temp
        sig_data_from_phy_valid.value = 1
        await RisingEdge(dut_phy_clk)
    sig_data_from_phy.value = 0
    sig_data_from_phy_valid.value = 0
    print("Gen_jesd_data: Clean Up")
    sig_data_from_phy._log.debug("gen_jesd_data: Data Send Complete")
    

    




    
    #for n in range(0,adc_data_to_transmit.shape[0]):

@cocotb.test()
async def jesd_test(dut):
    multilane_obj = []
    lanedelta = [0,0,0,0,0,0,0,0]
    for lidx in range(8):
        multilane_obj.append(jesd_bfm.jesd_mode30_lane_class(lanedelta[lidx]))
    adc_data = np.mod(np.arange(0,160*1000),4096)
    adc_data = np.where(adc_data>2047,adc_data-4096,adc_data) # Convert to signed data between -2048 to 2047
    # Add some data to the queues
    print("Lane0")
    multilane_obj[0].jesd_adcdata_to_66(adc_data[0::8])
    for widx in range(128):
        print(hex(multilane_obj[0].data_to_transmit[widx]))
    multilane_obj[1].jesd_adcdata_to_66(adc_data[2::8])
    print("Lane1")
    for widx in range(128):
        print(hex(multilane_obj[1].data_to_transmit[widx]))
    multilane_obj[2].jesd_adcdata_to_66(adc_data[4::8])
    print("Lane2")
    for widx in range(128):
        print(hex(multilane_obj[2].data_to_transmit[widx]))
    multilane_obj[3].jesd_adcdata_to_66(adc_data[6::8])
    print("Lane3")
    for widx in range(128):
        print(hex(multilane_obj[3].data_to_transmit[widx]))
    multilane_obj[4].jesd_adcdata_to_66(adc_data[1::8])
    print("Lane4")
    for widx in range(128):
        print(hex(multilane_obj[4].data_to_transmit[widx]))
    multilane_obj[5].jesd_adcdata_to_66(adc_data[3::8])
    print("Lane5")
    for widx in range(128):
        print(hex(multilane_obj[5].data_to_transmit[widx]))
    multilane_obj[6].jesd_adcdata_to_66(adc_data[5::8])
    print("Lane6")
    for widx in range(128):
        print(hex(multilane_obj[6].data_to_transmit[widx]))
    multilane_obj[7].jesd_adcdata_to_66(adc_data[7::8])
    print("Lane7")
    for widx in range(128):
        print(hex(multilane_obj[7].data_to_transmit[widx]))

    cocotb.start_soon(gen_jesd_data(multilane_obj,dut.i_data_from_phy,dut.i_data_from_phy_valid,dut.i_sys_ref,dut.phy_clk,dut.i_phy_clk_reset))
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
    data_to_write = 0 
    await axil_master.write(dut.ctb_JESD_TI_JMODE30_JESDCONTROL_ADDR.value, data_to_write.to_bytes(4,'little'))
    print(f"JESD Control Address = {dut.ctb_JESD_TI_JMODE30_JESDCONTROL_ADDR.value}  Data = {axi_temp_data}")
    data_to_write = 2**31
    await axil_master.write(dut.ctb_JESD_TI_JMODE30_JESDCONTROL_ADDR.value, data_to_write.to_bytes(4,'little'))
    print(f"JESD Control Address = {dut.ctb_JESD_TI_JMODE30_JESDCONTROL_ADDR.value}  Data = {axi_temp_data}")
    await Timer(250000, units="ns")
    #raise TestFailure(f"Counter value did not reset to 0.")
    raise TestSuccess("Test passed.")

set_top_level("tb_jesd_ti_jmode30_cocotb_1_0", "entity", "siriushdl")


