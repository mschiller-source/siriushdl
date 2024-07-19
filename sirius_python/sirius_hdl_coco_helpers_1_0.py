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

async def release_axi_reset(axil_master,addr,dut,data=255):
    # This could be customized to control reset order
    reset_status = await read_axi_int(axil_master,addr)
    dut._log.info(f"Reset Status Pre release Addr = {addr:0>8x} data = {reset_status:0>8x}")
    await write_axi_int(axil_master,addr,data)
    # because this is a generic reader we don't error if a reset is not the expected value after reset
    # but we do read back the reset status to confirm and print that in the log
    await Timer(time=Decimal(value=1000), units="ns")
    reset_status = await read_axi_int(axil_master,addr)
    dut._log.info(f"Reset Status Post Release Addr = {addr:0>8x} data = {reset_status:0>8x}")

async def verify_fpga_version(axil_master,dut,allow_failures=False):
# This assumes the following generics
# and will fail if allow_failures=false if this isn't the case
#      g_build_year                  : positive := 2024;
#      g_build_month                 : positive := 07;
#      g_build_day                   : positive := 18;
#      g_build_hour                  : natural  := 15;
#      g_build_minute                : natural  := 07;
#      g_build_second                : natural  := 33;
#      g_build_flags                 : std_logic_vector(7 downto 0) := x"7E";
#      g_build_major_version         : natural := 0;
#      g_build_minor_version         : natural := 1;
#      g_build_patch_version         : natural := 2;
#      g_build_git_hash              : std_logic_vector(31 downto 0) := x"DEADBEEF";  
# 
# It also assumes the dut has the following signals used for address (the )
#  signal ctb_fpgaver_day_month_year_addr    : natural := c_DBE_PROTO_TOP_FPGA_VER_ADDR+c_AXIMM_FPGA_VERSION_BUILD_DAY_MONTH_YEAR_ADDR; -- @suppress "Unused declaration"
#  signal ctb_fpgaver_hh_mm_ss_addr          : natural := c_DBE_PROTO_TOP_FPGA_VER_ADDR+c_AXIMM_FPGA_VERSION_BUILD_HH_MM_SS_ADDR; -- @suppress "Unused declaration"
#  signal ctb_fpgaver_semanticv_addr         : natural := c_DBE_PROTO_TOP_FPGA_VER_ADDR+c_AXIMM_FPGA_VERSION_SEMANTIC_VERSION_ADDR; -- @suppress "Unused declaration"
#  signal ctb_fpgaver_githash_addr           : natural := c_DBE_PROTO_TOP_FPGA_VER_ADDR+c_AXIMM_FPGA_VERSION_GIT_HASH_ADDR; -- @suppress "Unused declaration"
#  signal ctb_fpgaver_gitdesc_rom_addr       : natural := c_DBE_PROTO_TOP_FPGA_VER_ADDR+c_AXIMM_FPGA_VERSION_GITDESCRIBESTRING_ADDR; -- @suppress "Unused declaration"
    dut._log.info(f"Checking FPGA Version Registers")
    day_month_year = await read_axi_int(axil_master,dut.ctb_fpgaver_day_month_year_addr.value)
    hh_mm_ss = await read_axi_int(axil_master,dut.ctb_fpgaver_hh_mm_ss_addr.value)
    semanticv = await read_axi_int(axil_master,dut.ctb_fpgaver_semanticv_addr.value)
    githash = await read_axi_int(axil_master,dut.ctb_fpgaver_githash_addr.value)
    if allow_failures:
        dut._log.info(f"FPGA Versions detected: dmy: 0x{day_month_year:0>8X} hhmmss: 0x{hh_mm_ss:0>8X} semanticv: 0x{semanticv:0>8X} githash: 0x{githash:0>8X}")
    else:
        dut._log.info(f"FPGA Versions detected: dmy: 0x{day_month_year:0>8X} hhmmss: 0x{hh_mm_ss:0>8X} semanticv: 0x{semanticv:0>8X} githash: 0x{githash:0>8X}")
        dut._log.info(f"FPGA Versions Expect: dmy: 0x07E81207 hhmmss: 0x7E0F0721 semanticv: 0x00000102 githash: 0xDEADBEEF")
        # add verify code here
        assert day_month_year==0x07E81207,f"fpga_version dmy={day_month_year:0>8X} expected 0x07E81207"
        assert hh_mm_ss==0x7E0F0721,f"fpga_version hh_mm_ss={hh_mm_ss:0>8X} expected 0x7E0F0721"
        assert semanticv==0x00000102,f"fpga_version semanticv={semanticv:0>8X} expected 0x00000102"
        assert githash==0xDEADBEEF,f"fpga_version githash={githash:0>8X} expected 0xDEADBEEF"
    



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
        await write_axi_int(axil_master,dut.ctb_dc_HOSTBUSADDRESSI_addr.value,bank_address_start)
        data = await axif_master.read(mod_address, bytes_to_read)
    else:
        await write_axi_int(axil_master,dut.ctb_dc_HOSTBUSADDRESSQ_addr.value,bank_address_start)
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
        await write_axi_int(axil_master,dut.ctb_dc_HOSTBUSADDRESSI_addr.value,bank_address_start)
        await axif_master.write(mod_address, bytes_to_write)
    else:
        await write_axi_int(axil_master,dut.ctb_dc_HOSTBUSADDRESSQ_addr.value,bank_address_start)
        await axif_master.write(mod_address+2**24, bytes_to_write)