#--------------------------------------------------------------------------------
#--
#-- Unit name:  cocotb_jesd_ti_jmode30
#-- Created by: Matthew Schiller
#-- Description: CoCoTB Testbench jesd ti jmode30
#
#--------------------------------------------------------------------------------
#--Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
#-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
#--------------------------------------------------------------------------------
import typing
import cocotb
from vcst.utils import set_top_level
from sirius_python.sirius_hdl_coco_helpers_1_0 import parameterize_test
from cocotb.triggers import FallingEdge, RisingEdge,Timer,First,with_timeout
from cocotb.clock import Clock
from cocotbext.axi import AxiLiteBus, AxiLiteMaster
import os
import numpy as np
import math
import sirius_python.jesd_mode30_bfm_1_0 as jesd_bfm
from decimal import Decimal
from dataclasses import dataclass
import sys
import copy
from sirius_python.sirius_hdl_coco_helpers_1_0 import reset_dut, read_axi_int,jesd_axi_status_check,jesd_check_params,gen_jesd_data
import logging

    

    
async def check_jesd_data(j204_rx_clk,j204c_rx_avst_data,j204c_rx_avst_valid,j204c_link_ready,j204c_rx_cmd_valid,params:jesd_check_params) -> int:
    # first we want to look for the link ready signal to rise high
    t1 = RisingEdge(signal=j204c_link_ready)
    t2 = Timer(time=Decimal(value=500), unit='us') # we should see link ready in 500uS, if not FAIL
    await First(t1, t2)
    assert j204c_link_ready.value==1, "Expected J204C Link ready in less than 500uS"
    # now that the link is ready, we should be able to wait until a Rising edge of the rx_cmd_valid signal
    t1 = RisingEdge(signal=j204c_rx_cmd_valid)
    t2 = Timer(time=Decimal(value=10), unit='us')
    await First(t1, t2)
    await FallingEdge(signal=j204_rx_clk)
    frame_cnt = 0
    assert j204c_rx_cmd_valid.value==1, "A CMD valid should occur within 32 clocks of the link ready but no Rising edge was detected"
    assert j204c_rx_avst_valid.value==1, "Data should be valid at this point!"

    # at this point we should be synchronized with a multi-frame, but we don't really know where in the data we are.
    # since that might change depending on lane delays...
    # let's go ahead and take our starting counter from the actual data
    counter_value = int(j204c_rx_avst_data.value) % (2**12)
    Samples_processed = 0
    while j204c_rx_avst_valid.value==1 and Samples_processed<params.adc_samples_expected:
        if len(params.not_ready_samples)>0:
            if params.not_ready_samples[0]==Samples_processed:
                assert j204c_link_ready.value==0, f"Samples_processed = {Samples_processed} Expecting Ready=0"
                params.not_ready_samples.pop(0)
            else:
                assert j204c_link_ready.value==1, f"Samples_processed = {Samples_processed} Expecting Ready=1"         
        else:
            assert j204c_link_ready.value==1, f"Samples_processed = {Samples_processed} Expecting Ready=1"
        if (Samples_processed % 10000)==0:
            j204c_rx_avst_data._log.info(f"check_jesd_data: Processing ADC sample {Samples_processed}")        
        if frame_cnt==0:
            assert j204c_rx_cmd_valid.value==1,"Expected CMD valid, but did not receive a cmd Valid"
        else:
            assert j204c_rx_cmd_valid.value==0,"Unexpected CMD valid"
        for sampleidx in range(0,40):
            data_to_check = (int(j204c_rx_avst_data.value)//(2**(12*sampleidx))) % (2**12)
            if len(params.samples_to_not_check)>0:
                #print(f"samples_to_not_check.len = {len(samples_to_not_check)} sample_to_not_check={samples_to_not_check[0]} samples_processed = {Samples_processed}")
                if params.samples_to_not_check[0]==Samples_processed:
                    assert counter_value!=data_to_check,f"Samples_processed = {Samples_processed} sampleidx = {sampleidx} Expected data = {counter_value} Received Data={data_to_check}"
                    params.samples_to_not_check.pop(0)
                else:
                    assert counter_value==data_to_check,f"Samples_processed = {Samples_processed} sampleidx = {sampleidx} Expected data = {counter_value} Received Data={data_to_check}"
                
            else:
                #print(f"samples_to_not_check.len = {len(samples_to_not_check)} samples_processed = {Samples_processed}")
                assert counter_value==data_to_check,f"Samples_processed = {Samples_processed} sampleidx = {sampleidx} Expected data = {counter_value} Received Data={data_to_check}"
            counter_value = (counter_value+1) % (2**12)
            Samples_processed: int = Samples_processed + 1
        if frame_cnt==31:
            frame_cnt = 0
        else:
            frame_cnt: int = frame_cnt+1
        await FallingEdge(j204_rx_clk)
    assert Samples_processed>=params.adc_samples_expected
    return Samples_processed





        
        

        
async def jesd_test(dut,params_list:list[jesd_check_params]):
    enable_cnt = 0
    axil_master = AxiLiteMaster(AxiLiteBus.from_prefix(entity=dut, prefix="aximm"),
                                dut.aximm_clk_delta,
                                dut.i_aximm_reset)
    axil_master.write_if.log.setLevel(logging.WARNING) # type: ignore
    axil_master.read_if.log.setLevel(logging.WARNING) # type: ignore

    cocotb.start_soon(reset_dut(resetsig=dut.i_aximm_reset,clksig=dut.aximm_clk_delta, duration_ns=500))
    cocotb.start_soon(reset_dut(resetsig=dut.i_phy_clk_reset,clksig=dut.phy_clk, duration_ns=1000))
    cocotb.start_soon(reset_dut(resetsig=dut.i_jesd_reset,clksig=dut.j204_rx_clk, duration_ns=1500))
    await Timer(time=Decimal(value=200), unit="ns")
    dut._log.info(f"AXIMM Reset = {dut.i_aximm_reset.value}")
    dut._log.info(f"Phy Reset = {dut.i_phy_clk_reset.value}")
    dut._log.info(f"JESD Reset = {dut.i_jesd_reset.value}")
    await FallingEdge(dut.i_jesd_reset)
    await Timer(time=Decimal(value=1500), unit="ns")

    
    dut._log.info(f"AXIMM Reset = {dut.i_aximm_reset.value}")
    dut._log.info(f"Phy Reset = {dut.i_phy_clk_reset.value}")
    dut._log.info(f"JESD Reset = {dut.i_jesd_reset.value}")
    for params in params_list:
        dut._log.info(f"TestConfig # {enable_cnt} Beginning Test")

        adc_data_to_transmit: int = params.adc_samples_to_transmit
        adc_data = np.mod(np.arange(0,adc_data_to_transmit),4096)
        adc_data: np.ndarray[typing.Any, np.dtype[np.int64]] = np.where(adc_data>2047,adc_data-4096,adc_data) # Convert to signed data between -2048 to 2047
        


        gendata_ss = cocotb.start_soon(coro=gen_jesd_data(adc_data=adc_data,params=params,
                                                        sig_data_from_phy=dut.i_data_from_phy,
                                                        sig_data_from_phy_valid=dut.i_data_from_phy_valid,
                                                        sig_sys_ref=dut.i_sys_ref,dut_phy_clk=dut.phy_clk,
                                                        dut_phy_reset=dut.i_phy_clk_reset))
        checkdata_ss = cocotb.start_soon(coro=check_jesd_data(j204_rx_clk=dut.j204_rx_clk,
                                                            j204c_rx_avst_data=dut.o_j204c_rx_avst_data,
                                                            j204c_rx_avst_valid=dut.o_j204c_rx_avst_valid,
                                                            j204c_link_ready=dut.o_j204c_link_ready,
                                                            j204c_rx_cmd_valid=dut.o_j204c_rx_cmd_valid,
                                                            params=params))


        dut._log.info(f"JESD Control Address = {dut.ctb_JESD_TI_JMODE30_JESDCONTROL_ADDR.value}")
        
        data_to_write = 0 
        await axil_master.write(address=int(dut.ctb_JESD_TI_JMODE30_JESDCONTROL_ADDR.value), data=data_to_write.to_bytes(4,'little'))
        axi_temp_data = await read_axi_int(axil_master=axil_master,addr=int(dut.ctb_JESD_TI_JMODE30_JESDCONTROL_ADDR.value))
        dut._log.info(f"JESD Control Address = {dut.ctb_JESD_TI_JMODE30_JESDCONTROL_ADDR.value}  Data = {hex(axi_temp_data)}")
        data_to_write = 2**31 + 2**29
        await axil_master.write(address=int(dut.ctb_JESD_TI_JMODE30_JESDCONTROL_ADDR.value), data=data_to_write.to_bytes(4,'little'))
        axi_temp_data = await read_axi_int(axil_master=axil_master,addr=int(dut.ctb_JESD_TI_JMODE30_JESDCONTROL_ADDR.value))
        dut._log.info(f"JESD Control Address = {dut.ctb_JESD_TI_JMODE30_JESDCONTROL_ADDR.value}  Data = {hex(axi_temp_data)}")
        
        dut._log.info(f"Checking initial status, with expected CRC errors")

        dut._log.info(f"Checking initial status, with no expected CRC errors")
        cocotb.start_soon(coro=jesd_axi_status_check(axil_master=axil_master,
                                                    dut=dut,baseaddr=int(dut.ctb_JESD_TI_JMODE30_JESDCONTROL_ADDR.value),
                                                    checks_to_exec=len(params.expect_frame_lock),
                                                    expect_errors=params))

        #done_datagen_datacheck = Combine(gendata_ss,checkdata_ss)
        #max_time=Timer(5, unit="ms")
        Samples_processed=await with_timeout(trigger=checkdata_ss,timeout_time=100,timeout_unit='ms')
        unchecked_samples = 0
        while dut.o_j204c_link_ready.value==1:
            unchecked_samples: int = unchecked_samples + 1
            await FallingEdge(dut.j204_rx_clk)

        dut._log.info(f"TestConfig # {enable_cnt} Samples Sent {adc_data_to_transmit}  Samples Received {Samples_processed} unchecked_samples {unchecked_samples}")

        assert Samples_processed>0,"Samples Processed =0?"
        # Clear the JESD Enable
        data_to_write = 0 
        await axil_master.write(address=int(dut.ctb_JESD_TI_JMODE30_JESDCONTROL_ADDR.value), data=data_to_write.to_bytes(4,'little'))
        await Timer(time=Decimal(10000), unit="ns")
        assert dut.o_j204c_rx_avst_valid.value==0,f"Data Valid expected to be 0 after JESD disable"
        assert dut.o_j204c_link_ready.value==0,f"Link Ready expected to be 0 after JESD disable"
        enable_cnt = enable_cnt + 1

    #raise AssertionError(f"Counter value did not reset to 0.")
    cocotb.pass_test("Test passed.")

# The default expect errors configures to wait for Lane Lock and also to expect a CRC error on first check


paramsaligned = jesd_check_params(testlength=160000,checks=20)

parameterize_test(jesd_test,"All_Lanes_Aligned",[paramsaligned])

params_errors_pos = jesd_check_params(testlength=160000,checks=17)
params_errors_pos.expect_biterr[0]= 254
params_errors_pos.lanedelta = [0,1,2,3,4,5,6,7]

parameterize_test(jesd_test,"PositiveOffset",[params_errors_pos])

params_errors_neg = jesd_check_params(testlength=160000,checks=20)
params_errors_neg.expect_biterr[0] = 244
params_errors_neg.lanedelta = [0,-1,-2,-3,-4,-5,-6,-7]
parameterize_test(jesd_test,"NegativeOffset",[params_errors_neg])

params_errors_big = jesd_check_params(testlength=160000,checks=17)
params_errors_big.expect_biterr[0] = 174
params_errors_big.lanedelta= [00,20,40,60,80,100,120,140]

parameterize_test(jesd_test,"Big_offsets",[params_errors_big])


# Configure to have a bit error in the stream in a data bit
param_biterrdata = jesd_check_params(testlength=160000,checks=20)

param_biterrdata.inject_bit_error = [[132016],[-1],[-1],[-1],[-1],[-1],[-1],[-1]]

param_biterrdata.samples_to_not_check = [67184,67208,67224]
param_biterrdata.expect_crcerr[12]=1
parameterize_test(jesd_test,"Bit_Err_Data",[param_biterrdata])


# Configure to have a bit error in the stream in the header
# These are indexed by lane number, bit_errors and bit_sleps are lists of ints
param_biterrheader = jesd_check_params(testlength=160000,checks=20)

param_biterrheader.inject_bit_error = [[132065],[-1],[-1],[-1],[-1],[-1],[-1],[-1]]

param_biterrheader.expect_biterr[12]=1
parameterize_test(jesd_test,"Bit_Err_Header",[param_biterrheader])

# run three tests back to back to simulate the effect of changing channels

# a few settings are different

params_errors_posb = params_errors_pos.copy()
params_errors_posb.expect_jesderr[0] = 2
params_errors_bigb = params_errors_big.copy()

params_errors_bigb.expect_jesderr[0] = 2

parameterize_test(jesd_test,"ChannelChange",[paramsaligned,params_errors_posb,params_errors_bigb])


set_top_level(top_level="jesd_ti_jmode30_cocotb_1_0", top_level_type="entity", top_level_library="siriushdl")


