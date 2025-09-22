#--------------------------------------------------------------------------------
#--
#-- Unit name:  cocotb_aximm_datacollector_ddr_1_0
#-- Created by: Matthew Schiller
#-- Description: CoCoTB Testbench for datacollector DDR
#
#--------------------------------------------------------------------------------
#--Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
#-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
#--------------------------------------------------------------------------------
import typing
import cocotb
from vcst.utils import set_top_level, parameterize_test
from cocotb.result import TestSuccess, TestFailure
from cocotb.triggers import FallingEdge, RisingEdge,Timer,First,with_timeout
from cocotb.clock import Clock
from cocotbext.axi import AxiStreamBus,AxiBus,AxiLiteBus, AxiLiteMaster,AxiMaster,AxiRam,AxiStreamSource
import os
import numpy as np
import math
import sirius_python.jesd_mode30_bfm_1_0 as jesd_bfm
from decimal import Decimal
from dataclasses import dataclass
import sys
import copy
import struct
from sirius_python.sirius_hdl_coco_helpers_1_0 import reset_dut, read_axi_int,write_axi_int,release_axi_reset,read_axif_bank,write_axif_bank
import logging
#logging.basicConfig(filename='/tmp/aximm_datacollector.log',encoding='utf-8', level=logging.DEBUG)

class dc_params:
    num_data_samples_to_generate: int
    testmode : int
    test_host_bytes : int
    #start_expect_lane_lock:int
    #expect_lane_lock:list[int]
    #inject_bit_error:list[list[int]]
    def copy(self):
        return copy.deepcopy(self)
    def __init__(self,testmode:int,test_data_samples:int,test_host_bytes:int,test_banks:int):
        self.num_data_samples_to_generate: int = test_data_samples
        self.testmode = testmode
        self.test_host_bytes = test_host_bytes
        self.test_banks = test_banks
        #self.start_expect_lane_lock = 2
        #self.lanedelta:list[int] = [0,0,0,0,0,0,0,0]
    

async def test_axif_interface(dut,axil_master,ram_to_test:int,testbytes:int,testbanks:int):
    # axil_master and axif_master are the axi-lite and axi-full master objects
    # ram_to_test.  When 0, we'll read/write from Memory A, when 1, we'll read/write from memoryB
    # That effectively becomes the 24th address bit from the axi-full master
    
    # Convert Testbytes into an even multiple of 16
    # 16 is the bus width of the Host interface, eg 128-bits
    testbytes = testbytes - (testbytes%16)


    # Reserve 1 32-bit word for the bank number (as a UINT32)
    testbytes = testbytes - 4
    ints_to_write = range(testbytes)
    ints_to_write = [i%256 for i in ints_to_write]
    cntbytes_to_write=struct.pack(f"{len(ints_to_write)}B", *ints_to_write)   
    #cntbytes_to_write = bytes()
    #for d_write in ints_to_write:
    #    cntbytes_to_write += struct.pack("B",d_write%256)

    
    for curbank in range(testbanks):
        dut._log.info(f"Writeing Bank {curbank}/{testbanks-1} (not testing all banks) of axi memory")
        bytes_to_write = curbank.to_bytes(4,'little') + cntbytes_to_write
        # always start writes from the base address from the bank.
        ddr_address = curbank*(2**24)
        await write_axif_bank(dut,axil_master,ddr_address, bytes_to_write, ram_to_test)
    
    # once all the writes are complete... Read back the bank data but do it in reverse order
    for curbank in range(testbanks-1,-1,-1):
        dut._log.info(f"Reading Bank {curbank}/{testbanks-1} (not testing all banks) of axi memory")
        ddr_address = curbank*(2**24)
        check_bytes = curbank.to_bytes(4,'little') + cntbytes_to_write
        data_from_ram = await read_axif_bank(dut,axil_master,ddr_address, testbytes+4, ram_to_test) # type: ignore
        assert check_bytes==data_from_ram,f"Ram Read did not match expected check bytes"

        
@cocotb.coroutine
async def dc_test(dut,params_list:list[dc_params]):
    axil_master = AxiLiteMaster(AxiLiteBus.from_prefix(entity=dut, prefix="aximml"),
                                dut.aximml_clk,
                                dut.i_aximm_reset)
    
    #axif_master = AxiMaster(AxiBus.from_prefix(dut, "aximmf"), dut.aximml_clk, dut.uut.axi_host_reset)
    ddra_mem = AxiRam(bus=AxiBus.from_prefix(dut,"ddra"),clock=dut.ddr_clkA,reset=dut.uut.ddra_reset,size=2**33)
    ddrb_mem = AxiRam(bus=AxiBus.from_prefix(dut,"ddrb"),clock=dut.ddr_clkB,reset=dut.uut.ddrb_reset,size=2**33)

    #note test bench does not actually TEST the data collector ports.... We prolly should implement that eventually.
    
    axis_source = AxiStreamSource(bus=AxiStreamBus.from_prefix(dut, "input_message"), clock=dut.dsp_clk, reset=dut.uut.dsp_reset)
    axis_subg_source = AxiStreamSource(bus=AxiStreamBus.from_prefix(dut, "input_subg_message"), clock=dut.dsp_clk, reset=dut.uut.dsp_reset)

    axil_master.write_if.log.setLevel(logging.WARNING) # type: ignore
    axil_master.read_if.log.setLevel(logging.WARNING) # type: ignore
    ddra_mem.write_if.log.setLevel(logging.WARNING) # type: ignore
    ddra_mem.read_if.log.setLevel(logging.WARNING) # type: ignore
    ddrb_mem.write_if.log.setLevel(logging.WARNING) # type: ignore
    ddrb_mem.read_if.log.setLevel(logging.WARNING) # type: ignore       
    cocotb.start_soon(reset_dut(resetsig=dut.i_aximm_reset,clksig=dut.aximml_clk, duration_ns=500))
    await Timer(time=Decimal(value=1000), units="ns")
    # Main AXI registers should be available
    # Release the remaining resets via AXI control
    await release_axi_reset(axil_master,dut.ctb_dc_reset_reg_addr.value,dut)
    await Timer(time=Decimal(value=100), units="ns")
    # Check that resets are released
    dut._log.info(f"AXIMM Reset = {dut.uut.i_aximml_reset.value}")
    dut._log.info(f"Axi Host Reset = {dut.uut.axi_host_reset.value}")
    dut._log.info(f"DSP Reset = {dut.uut.dsp_reset.value}")
    dut._log.info(f"DDRA Reset = {dut.uut.ddra_reset.value}")
    dut._log.info(f"DDRB Reset = {dut.uut.ddrb_reset.value}")
    assert dut.uut.i_aximml_reset.value==0,f"Expected aximml to be out of reset"
    assert dut.uut.axi_host_reset.value==0,f"Expected Host to be out of reset"
    assert dut.uut.dsp_reset.value==0,f"Expected DSP logic to be out of reset"
    assert dut.uut.ddra_reset.value==0,f"Expected DDRA logic to be out of reset"
    assert dut.uut.ddrb_reset.value==0,f"Expected DDRB logic to be out of reset"

    for params in params_list:
        if params.testmode==0:
            # Implement read/writes to memory 
            await test_axif_interface(dut,axil_master,0,params.test_host_bytes,params.test_banks)
        elif params.testmode==1:
            await test_axif_interface(dut,axil_master,1,params.test_host_bytes,params.test_banks)
        else:
            print('Test Mode NOT implemented yet')
        

    #raise TestFailure(f"Counter value did not reset to 0.")
    raise TestSuccess("Test passed.")

# The default expect errors configures to wait for Lane Lock and also to expect a CRC error on first check


param_host_intI = dc_params(testmode=0,test_data_samples=160000,test_host_bytes=8192,test_banks=8)
param_host_intQ = dc_params(testmode=1,test_data_samples=160000,test_host_bytes=8192,test_banks=8)

parameterize_test(dc_test,"HostAccessI",[param_host_intI])
parameterize_test(dc_test,"HostAccessQ",[param_host_intQ])
set_top_level(top_level="aximm_datacollector_ddr_cocotb_2_0", top_level_type="entity", top_level_library="siriushdl")


