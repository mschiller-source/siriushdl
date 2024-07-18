# cocotb_jesd_ti_jmode30_1_0.py (extended)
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
import jesd_mode30_bfm_1_0 as jesd_bfm
from decimal import Decimal
from dataclasses import dataclass
import sys
import copy
import struct

class dc_params:
    num_data_samples_to_generate: int
    testmode : int
    test_host_bytes : int
    #start_expect_lane_lock:int
    #expect_lane_lock:list[int]
    #inject_bit_error:list[list[int]]
    def copy(self):
        return copy.deepcopy(self)
    def __init__(self,testmode:int,test_data_samples:int,test_host_bytes:int):
        self.num_data_samples_to_generate: int = test_data_samples
        self.testmode = testmode
        self.test_host_bytes = test_host_bytes
        #self.start_expect_lane_lock = 2
        #self.lanedelta:list[int] = [0,0,0,0,0,0,0,0]
    

        

async def reset_dut(resetsig,clksig,duration_ns) -> None:
    resetsig._log.debug("Reset Asserted")
    resetsig.value = 1
    await Timer(duration_ns, units="ns")
    await RisingEdge(clksig)
    resetsig.value = 0
    resetsig._log.debug("Reset complete")



async def read_axi_int(axil_master,addr:int,size:int=4,signed=False) -> int:
    axi_temp_data = await axil_master.read(addr, size)
    temp: int = int.from_bytes(axi_temp_data.data, "little")
    if signed:
        temp = temp - (2**(size*8));
    return temp

async def write_axi_int(axil_master,addr,data,size=4,signed=False) -> None:
    await axil_master.write(addr, data.to_bytes(size,byteorder='little',signed=signed))

async def release_axi_reset(axil_master,dut):
    # This could be customized to control reset order
    await write_axi_int(axil_master,dut.ctb_reset_reg_addr.value,15)



async def read_axif_bank(dut,axil_master,axif_master,address:int, bytes_to_read:int, ram_to_test:int):
    print(f"read_axif called  address={address} bytes_to_read={bytes_to_read} ram_to_test={bytes_to_read}")
    # this function wraps the axi read blocks with bank switching knowledge
    start_address = address
    # calculate the last address read
    # so if 4 bytes are read from address 0, this would 
    # start_Address=0
    # end_address=3
    end_address = address+bytes_to_read-1

    bank_address_start = start_address//(2**24)
    bank_address_end = end_address//(2**24)
    assert bank_address_start==bank_address_end,f"Can't Burst across a bank address!"
    
    mod_address = start_address % (2**24)
    dut._log.info(f"AXI Read Started")
    # Set the bank address
    if ram_to_test==0:
        await write_axi_int(axil_master,dut.ctb_HOSTBUSADDRESSI_addr.value,bank_address_start)
        data = await axif_master.read(mod_address, bytes_to_read)
    else:
        await write_axi_int(axil_master,dut.ctb_HOSTBUSADDRESSQ_addr.value,bank_address_start)
        data = await axif_master.read(mod_address+2**24, bytes_to_read)
    dut._log.info(f"AXI Read complete")
    return data

async def write_axif_bank(dut,axil_master,axif_master,address:int, bytes_to_write:bytes, ram_to_test:int):
    # this function wraps the axi read blocks with bank switching knowledge
    start_address = address
    # calculate the last address read
    # so if 4 bytes are read from address 0, this would 
    # start_Address=0
    # end_address=3
    end_address = address+len(bytes_to_write)-1

    bank_address_start = start_address//(2**24)
    bank_address_end = end_address//(2**24)
    assert bank_address_start==bank_address_end,f"Can't Burst across a bank address!"
    
    mod_address = start_address % (2**24)

    # Set the bank address
    if ram_to_test==0:
        await write_axi_int(axil_master,dut.ctb_HOSTBUSADDRESSI_addr.value,bank_address_start)
        await axif_master.write(mod_address, bytes_to_write)
    else:
        await write_axi_int(axil_master,dut.ctb_HOSTBUSADDRESSQ_addr.value,bank_address_start)
        await axif_master.write(mod_address+2**24, bytes_to_write)


async def test_axif_interface(dut,axil_master,axif_master,ram_to_test:int,testbytes:int):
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

    
    for curbank in range(512):
        dut._log.info(f"Writeing Bank {curbank}/511 of axi memory")
        bytes_to_write = curbank.to_bytes(4,'little') + cntbytes_to_write
        # always start writes from the base address from the bank.
        ddr_address = curbank*(2**24)
        await write_axif_bank(dut,axil_master,axif_master,ddr_address, bytes_to_write, ram_to_test)
    
    # once all the writes are complete... Read back the bank data but do it in reverse order
    for curbank in range(511,-1,-1):
        dut._log.info(f"Reading Bank {curbank}/511 of axi memory")
        ddr_address = curbank*(2**24)
        check_bytes = curbank.to_bytes(4,'little') + cntbytes_to_write
        data_from_ram = await read_axif_bank(dut,axil_master,axif_master,ddr_address, testbytes+4, ram_to_test)
        assert check_bytes==data_from_ram.data,f"Ram Read did not match expected check bytes"

        
@cocotb.coroutine
async def dc_test(dut,params_list:list[dc_params]):
    axil_master = AxiLiteMaster(AxiLiteBus.from_prefix(entity=dut, prefix="aximml"),
                                dut.aximml_clk,
                                dut.i_aximm_reset)
    
    axif_master = AxiMaster(AxiBus.from_prefix(dut, "aximmf"), dut.aximml_clk, dut.uut.axi_host_reset)
    ddra_mem = AxiRam(bus=AxiBus.from_prefix(dut,"ddra"),clock=dut.ddr_clkA,reset=dut.uut.ddra_reset,size=2**33)
    ddrb_mem = AxiRam(bus=AxiBus.from_prefix(dut,"ddrb"),clock=dut.ddr_clkB,reset=dut.uut.ddrb_reset,size=2**33)
    axis_source = AxiStreamSource(bus=AxiStreamBus.from_prefix(dut, "input_message"), clock=dut.dsp_clk, reset=dut.uut.dsp_reset)

    cocotb.start_soon(reset_dut(resetsig=dut.i_aximm_reset,clksig=dut.aximml_clk, duration_ns=500))
    await Timer(time=Decimal(value=1000), units="ns")
    # Main AXI registers should be available
    # Release the remaining resets via AXI control
    await release_axi_reset(axil_master,dut)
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
            # Implement read/writes to memory over axif_master
            await test_axif_interface(dut,axil_master,axif_master,0,params.test_host_bytes)
        elif params.testmode==1:
            await test_axif_interface(dut,axil_master,axif_master,1,params.test_host_bytes)
        else:
            print('Test Mode NOT implemented yet')
        

    #raise TestFailure(f"Counter value did not reset to 0.")
    raise TestSuccess("Test passed.")

# The default expect errors configures to wait for Lane Lock and also to expect a CRC error on first check


param_host_intI = dc_params(testmode=0,test_data_samples=160000,test_host_bytes=8192)
param_host_intQ = dc_params(testmode=1,test_data_samples=160000,test_host_bytes=8192)

parameterize_test(dc_test,"HostAccessI",[param_host_intI])
parameterize_test(dc_test,"HostAccessQ",[param_host_intQ])
set_top_level(top_level="aximm_datacollector_ddr_cocotb_1_0", top_level_type="entity", top_level_library="siriushdl")


