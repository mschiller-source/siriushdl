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

# For these functions to work properly.
# the following must be defined in the COCOTB VHDL:
# Typically these are pulled from the Cheby Constants file.
# ctb_reset_reg_addr
# ctb_HOSTBUSADDRESSI_addr
# ctb_HOSTBUSADDRESSQ_addr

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
        temp = temp - (2**(size*8))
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