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
import dbe_proto_top_consts as dbe_mm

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
#      g_build_day                   : positive := 25;
#      g_build_hour                  : natural  := 08;
#      g_build_minute                : natural  := 59;
#      g_build_second                : natural  := 45;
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
        dut._log.info(f"FPGA Versions Expect: dmy: 0x07E81907 hhmmss: 0x7E083B2D semanticv: 0x00000102 githash: 0xDEADBEEF")
        # add verify code here
        assert day_month_year==0x07E81907,f"fpga_version dmy={day_month_year:0>8X} expected 0x07E81907"
        assert hh_mm_ss==0x7E083B2D,f"fpga_version hh_mm_ss={hh_mm_ss:0>8X} expected 0x7E083B2D"
        assert semanticv==0x00000102,f"fpga_version semanticv={semanticv:0>8X} expected 0x00000102"
        assert githash==0xDEADBEEF,f"fpga_version githash={githash:0>8X} expected 0xDEADBEEF"
    



async def read_axif_bank(dut,axil_master,address:int, bytes_to_read:int, ram_to_test:int):
    print(f"read_axif called  address={address} bytes_to_read={bytes_to_read} ram_to_test={ram_to_test}")
    if ram_to_test>1:
        raise AssertionError
    if ram_to_test<0:
        raise AssertionError        
    bytes_left_to_read = bytes_to_read
    #bytes_completed = 0
    cur_address = address
    bytedata = bytes(0)
    while bytes_left_to_read>0:
        #print(f"read_axif_bank: bytes_left_to_read={bytes_left_to_read} cur_address={cur_address}")
        #if bytes_completed%(2**16)==0:
        #    print(f"read_extddr: Bytes Completed {bytes_completed} bytes left to read {bytes_left_to_read}")
        # Verify not busy
        #self.check_ddr_busy()
        # read 64 bytes from ram at the cur address

        low_address = cur_address % (2**32)
        await write_axi_int(axil_master,dbe_mm.ADDR_DBE_PROTO_TOP_DATACOLLECTOR+dbe_mm.ADDR_AXIMM_DATACOLLECTOR_DDR_HOSTCTRL0,low_address)

        ctrl_word = cur_address >> 32
        if ctrl_word>=256:
            raise AssertionError
        ctrl_word = ctrl_word + 2**dbe_mm.AXIMM_DATACOLLECTOR_DDR_HOSTCTRL1_SETADDRESS_OFFSET

        ctrl_word = ctrl_word + ram_to_test*(2**dbe_mm.AXIMM_DATACOLLECTOR_DDR_HOSTCTRL1_RAMSELECT_OFFSET)
        await write_axi_int(axil_master,dbe_mm.ADDR_DBE_PROTO_TOP_DATACOLLECTOR+dbe_mm.ADDR_AXIMM_DATACOLLECTOR_DDR_HOSTCTRL1,ctrl_word)
        axi_busy=1
        while axi_busy==1:
            #print(f"read_axif_bank: waiting for busy")
            temp=await read_axi_int(axil_master,dbe_mm.ADDR_DBE_PROTO_TOP_DATACOLLECTOR+dbe_mm.ADDR_AXIMM_DATACOLLECTOR_DDR_HOSTCTRL1)
            axi_busy = (temp>>30) % 2
        cur_address = cur_address + 64
        # Capture the 64 bytes we've read and convert to bytes
        data = await axil_master.read(dbe_mm.ADDR_DBE_PROTO_TOP_DATACOLLECTOR+dbe_mm.ADDR_AXIMM_DATACOLLECTOR_DDR_HOSTDATAR_0_HOSTREADDATA, 64)
        bytedata += data.data
        bytes_left_to_read = bytes_left_to_read - 64
        #bytes_completed = bytes_completed + 64
    #print(f"read_extddr: Read Complete")
    return bytedata[0:bytes_to_read]



async def write_axif_bank(dut,axil_master,address:int, bytes_to_write:bytes, ram_to_test:int):
        bytes_written = 0
        cur_address = address
        if ram_to_test>1:
            raise AssertionError
        if ram_to_test<0:
            raise AssertionError
        while len(bytes_to_write)>bytes_written:
            # Verify not busy
            #self.check_ddr_busy()
            #if bytes_written%(2**16)==0:
                #print(f"write_extddr: Bytes Written = {bytes_written}")
            # Write new data to write data registers
            if len(bytes_to_write)>=(bytes_written+64):
                burst_bytes = bytes_to_write[bytes_written:bytes_written+64]
                #print(f"Bursting of len {len(burst_bytes)}")
                await axil_master.write(dbe_mm.ADDR_DBE_PROTO_TOP_DATACOLLECTOR+dbe_mm.ADDR_AXIMM_DATACOLLECTOR_DDR_HOSTDATAW_0_HOSTWRITEDATA, burst_bytes)
                bytes_written = bytes_written + 64
            else:
                bytes_to_extend = 64 - (len(bytes_to_write)-bytes_written)
                burst_bytes = bytes_to_write[bytes_written:len(bytes_to_write)]
                #print(f"Bursting of len {len(burst_bytes)} being extended by {bytes_to_extend}")
                burst_bytes += bytes(bytes_to_extend)
                await axil_master.write(dbe_mm.ADDR_DBE_PROTO_TOP_DATACOLLECTOR+dbe_mm.ADDR_AXIMM_DATACOLLECTOR_DDR_HOSTDATAW_0_HOSTWRITEDATA, burst_bytes)
                bytes_written = bytes_written + 64
            #Execute the actual write

            low_address = cur_address % (2**32)
            await write_axi_int(axil_master,dbe_mm.ADDR_DBE_PROTO_TOP_DATACOLLECTOR+dbe_mm.ADDR_AXIMM_DATACOLLECTOR_DDR_HOSTCTRL0,low_address)

            ctrl_word = cur_address >> 32               
            if ctrl_word>=256:
                raise AssertionError
            ctrl_word = ctrl_word + 2**dbe_mm.AXIMM_DATACOLLECTOR_DDR_HOSTCTRL1_SETADDRESS_OFFSET

            # set the write flag
            ctrl_word = ctrl_word + 2**dbe_mm.AXIMM_DATACOLLECTOR_DDR_HOSTCTRL1_RW_FLAG_OFFSET
            # set the ram flag

            ctrl_word = ctrl_word + ram_to_test*(2**dbe_mm.AXIMM_DATACOLLECTOR_DDR_HOSTCTRL1_RAMSELECT_OFFSET)
            await write_axi_int(axil_master,dbe_mm.ADDR_DBE_PROTO_TOP_DATACOLLECTOR+dbe_mm.ADDR_AXIMM_DATACOLLECTOR_DDR_HOSTCTRL1,ctrl_word)
            cur_address = cur_address + 64
