#--------------------------------------------------------------------------------
#--
#-- Unit name:  sirius_hdl_coco_helpers_1_0.py
#-- Created by: Matthew Schiller
#-- Description: Various Helpers for Coco Testbench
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
import jesd_mode30_bfm_1_0 as jesd_bfm
from decimal import Decimal
from dataclasses import dataclass
import sys
import copy
import dbe_proto_top_consts as dbe_mm
from scipy.io import savemat
# For these functions to work properly.
# the following must be defined in the COCOTB VHDL:
# Typically these are pulled from the Cheby Constants file.
# ctb_reset_reg_addr
# ctb_HOSTBUSADDRESSI_addr
# ctb_HOSTBUSADDRESSQ_addr


class sg_sched_params:
    packets_to_sim      :int
    packets_to_check    :list[int]
    init_sample_count   : int
    
    packet_size         : int
    samples_per_dword   : int
    def copy(self):
        return copy.deepcopy(self)
    def __init__(self,packets_to_sim:int,packets_to_check:list[int],samples_per_dword:int=16,packet_size:int=8192,init_sample_count:int=0x80000):
       self.packets_to_sim = packets_to_sim
       self.packets_to_check = packets_to_check
       self.packet_size=packet_size//samples_per_dword
       self.samples_per_dword = samples_per_dword
       self.init_sample_count = init_sample_count

class sg_ovbuff_params:
    packet_samples_acked:int
    packet_size:int # units samples_per_dword
    packets_to_check:int
    samples_per_dword:int
    packets_to_sim:int
    input_packet_size : int
    init_sample_count : int
    first_packet_sample_num:list[int]

    fft_scale_sched:list[int]
    def copy(self):
        return copy.deepcopy(self)
    def __init__(self,packets_to_sim:int,packets_to_check:int,first_packet_sample_num:list[int],fft_scale_sched:list[int],packet_samples_acked:int=6144,samples_per_dword:int=16,packet_size:int=8192,input_packet_size:int=320,init_sample_count:int=0x80000):
       self.packets_to_sim = packets_to_sim
       self.packets_to_check = packets_to_check
       self.packet_samples_acked=packet_samples_acked//samples_per_dword
       self.input_packet_size = input_packet_size
       self.packet_size=packet_size//samples_per_dword
       self.samples_per_dword = samples_per_dword
       self.first_packet_sample_num = [x // samples_per_dword for x in first_packet_sample_num]
       self.init_sample_count = init_sample_count
       self.fft_scale_sched = fft_scale_sched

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
    day_month_year = await read_axi_int(axil_master,dbe_mm.ADDR_DBE_PROTO_TOP_FPGA_VER+dbe_mm.ADDR_AXIMM_FPGA_VERSION_BUILD_DAY_MONTH_YEAR)
    hh_mm_ss = await read_axi_int(axil_master,dbe_mm.ADDR_DBE_PROTO_TOP_FPGA_VER+dbe_mm.ADDR_AXIMM_FPGA_VERSION_BUILD_HH_MM_SS)
    semanticv = await read_axi_int(axil_master,dbe_mm.ADDR_DBE_PROTO_TOP_FPGA_VER+dbe_mm.ADDR_AXIMM_FPGA_VERSION_SEMANTIC_VERSION)
    githash = await read_axi_int(axil_master,dbe_mm.ADDR_DBE_PROTO_TOP_FPGA_VER+dbe_mm.ADDR_AXIMM_FPGA_VERSION_GIT_HASH)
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
    dut._log.info(f"Done Checking FPGA Version Registers")
    



async def read_axif_bank(dut,axil_master,address:int, bytes_to_read:int, ram_to_test:int):
    dut._log.info(f"read_axif called  address={address} bytes_to_read={bytes_to_read} ram_to_test={ram_to_test}")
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
        print(f"read_axif_bank: bytes_left_to_read={bytes_left_to_read} cur_address={cur_address} ram_to_test={ram_to_test}")
        dut._log.info(f"read_axif_bank: bytes_left_to_read={bytes_left_to_read} cur_address={cur_address} ram_to_test={ram_to_test}")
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

class jesd_check_params:
    start_expect_lane_lock:int
    start_expect_framelock:int
    expect_lane_lock:list[int]
    expect_frame_lock:list[int]
    expect_crcerr:list[int]
    expect_biterr:list[int]
    expect_jesderr:list[int]
    #Parameters for the DataChecker
    adc_samples_expected:int
    samples_to_not_check:list[int]
    not_ready_samples:list[int]
    #Parameters for DataGenerator
    inject_bit_error:list[list[int]]
    bit_slips:list[list[int]]
    lanedelta:list[int]
    adc_samples_to_transmit:int
    def copy(self):
        return copy.deepcopy(self)
    def __init__(self,testlength,checks):
        self.start_expect_lane_lock = 2
        self.start_expect_framelock = 2
        self.expect_lane_lock:list[int] = []
        self.expect_crcerr:list[int] = []
        for idx in range(0,checks):
            self.expect_lane_lock.append(int(255))
            self.expect_crcerr.append(int(0))
        self.expect_frame_lock:list[int]=self.expect_lane_lock.copy()

        self.expect_biterr:list[int] = self.expect_crcerr.copy()
        self.expect_jesderr:list[int] = self.expect_crcerr.copy()
        # we expect CRC error initially.
        self.expect_crcerr[0] = 255


        self.adc_samples_expected:int = (testlength*80)//100
        self.adc_samples_to_transmit:int = testlength
        self.samples_to_not_check:list[int] = []
        self.not_ready_samples:list[int] = []
        self.inject_bit_error: list[list[int]] = [[-1],[-1],[-1],[-1],[-1],[-1],[-1],[-1]]
        self.bit_slips:list[list[int]]=[[],[],[],[],[],[],[],[]]
        self.lanedelta:list[int] = [0,0,0,0,0,0,0,0]

def jesd_data_available_multi_lane(multilane_obj) -> bool:
    dataavailable = True
    for lane in multilane_obj:
        dataavailable = dataavailable and lane.lane_data_available()
    return dataavailable

async def gen_jesd_data(adc_data,params,sig_data_from_phy,sig_data_from_phy_valid,sig_sys_ref,dut_phy_clk,dut_phy_reset) -> None:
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

    multilane_obj:list[typing.Any] = []
    #lanedelta = [0,0,0,0,0,0,0,0]
    for lidx in range(8):
        multilane_obj.append(jesd_bfm.jesd_mode30_lane_class(params.lanedelta[lidx],params.bit_slips[lidx]))
    # Add some data to the queues
    #dut._log.debug("Lane0")
    sig_data_from_phy._log.info("gen_jesd_data: Prepocessing data for lane 0")
    multilane_obj[0].jesd_adcdata_to_66(adc_data[0::8],params.inject_bit_error[0])
    sig_data_from_phy._log.info("gen_jesd_data: Prepocessing data for lane 1")
    multilane_obj[1].jesd_adcdata_to_66(adc_data[2::8],params.inject_bit_error[1])
    sig_data_from_phy._log.info("gen_jesd_data: Prepocessing data for lane 2")
    multilane_obj[2].jesd_adcdata_to_66(adc_data[4::8],params.inject_bit_error[2])
    sig_data_from_phy._log.info("gen_jesd_data: Prepocessing data for lane 3")
    multilane_obj[3].jesd_adcdata_to_66(adc_data[6::8],params.inject_bit_error[3])
    sig_data_from_phy._log.info("gen_jesd_data: Prepocessing data for lane 4")
    multilane_obj[4].jesd_adcdata_to_66(adc_data[1::8],params.inject_bit_error[4])
    sig_data_from_phy._log.info("gen_jesd_data: Prepocessing data for lane 5")
    multilane_obj[5].jesd_adcdata_to_66(adc_data[3::8],params.inject_bit_error[5])
    sig_data_from_phy._log.info("gen_jesd_data: Prepocessing data for lane 6")
    multilane_obj[6].jesd_adcdata_to_66(adc_data[5::8],params.inject_bit_error[6])
    sig_data_from_phy._log.info("gen_jesd_data: Prepocessing data for lane 7")
    multilane_obj[7].jesd_adcdata_to_66(adc_data[7::8],params.inject_bit_error[7])


    sig_data_from_phy.value = 0
    sig_data_from_phy_valid.value = 0
    sig_sys_ref.value = 0
    #print("Gen_jesd_data: Waiting for reset")
    sig_data_from_phy._log.info("gen_jesd_data: Waiting for Reset!")
    #await RisingEdge(dut_phy_reset)
    await RisingEdge(signal=dut_phy_clk)
    while dut_phy_reset.value==1:
       await RisingEdge(signal=dut_phy_clk) 
    await Timer(time=Decimal(15000), units="ns")
    await RisingEdge(signal=dut_phy_clk)
    await RisingEdge(signal=dut_phy_clk)
    await RisingEdge(signal=dut_phy_clk)

    # Now we should be able to use a while loop to pop 32 bit values off the data
    # When we form data:

    # Lane 0 is bits 31:0
    # Lane 1 is bits 63:32
    # Lane 2 is bits 95:64
    # etc
    # Within the 32bits, the first bit transmitted will be bit 31,63,95 etc.
    # to accomplish this a helper function from the class will be used.
    sig_data_from_phy._log.info("gen_jesd_data: Sending Data on all lanes!")
    #print("Gen_jesd_data: Sending Data")
    sysref_cnt = 0
    sigphy_valid_cnt = 0
    while jesd_data_available_multi_lane(multilane_obj):
        temp = 0
        if sysref_cnt<32:
            sig_sys_ref.value = 1
        else:
            sig_sys_ref.value = 0
        if sysref_cnt==65:  # normally sysref is every 32*66 bits, but because we are operating with a 32-bit word, this occurs every 66 words, While it's okay for sysref to be continous it need not be in real hardware
            sysref_cnt = 0
        else:
            sysref_cnt: int = sysref_cnt + 1
        for lidx in range(len(multilane_obj)):
            data_to_send = multilane_obj[lidx].get32_int()
            #print(f"sigphy_valid_cnt = {sigphy_valid_cnt} lidx = {lidx} data to send {data_to_send}")
            #print(f"data_to_send hex: {hex(data_to_send)}")
            temp = temp + (data_to_send) * (2**(32*lidx))
        sigphy_valid_cnt: int = sigphy_valid_cnt + 1
        sig_data_from_phy.value = temp
        sig_data_from_phy_valid.value = 1
        await RisingEdge(signal=dut_phy_clk)
    sig_data_from_phy.value = 0
    sig_data_from_phy_valid.value = 0
    #print("Gen_jesd_data: Clean Up")
    sig_data_from_phy._log.info("gen_jesd_data: Data Send Complete")

async def jesd_axi_status_check(axil_master,dut,baseaddr,checks_to_exec,expect_errors:jesd_check_params) -> None:
    # we need to read all the registers every 100us or so.

    # When this is called we will first wait for the lane locks to be valid
    # we'll just spam read the lane lock and then framelock registers
    LaneLock = await read_axi_int(axil_master,baseaddr+dbe_mm.ADDR_JESD_TI_JMODE30_LANELOCK)
    if expect_errors.start_expect_lane_lock==2:
        # when we expect lane lock, we just delay until lane lock actually occurs
        while LaneLock!=255:
            LaneLock = await read_axi_int(axil_master,baseaddr+dbe_mm.ADDR_JESD_TI_JMODE30_LANELOCK)
            dut._log.info(f"LOOP LaneLock = {LaneLock}")
    elif expect_errors.start_expect_lane_lock==1:
        assert LaneLock==255,"Lanes Not Locked, when we expected Lane Lock"
    else:
        assert LaneLock!=255,"Lanes Locked, when we didn't expect Lane Lock"

    FrameLock=await read_axi_int(axil_master=axil_master,addr=baseaddr+dbe_mm.ADDR_JESD_TI_JMODE30_FRAMELOCK)
    if expect_errors.start_expect_framelock==2:
        # when we expect Frame lock, we just delay until Frame lock actually occurs
        while FrameLock!=255:
            FrameLock=await read_axi_int(axil_master=axil_master,addr=baseaddr+dbe_mm.ADDR_JESD_TI_JMODE30_FRAMELOCK)
            dut._log.info(f"LOOP FrameLock = {FrameLock}")
    elif expect_errors.start_expect_framelock==1:
        assert FrameLock==255,"Frames Not Locked, when we expected Frame Lock"
    else:
        assert FrameLock!=255,"Frames Locked, when we didn't expect Frame Lock"
    # For all tests we will wait until the lane locks before starting axi status checks
    dut._log.info(f"AXI Status Check Starting")
    check_number = 0
    while checks_to_exec>0 or checks_to_exec<0: # negative checks to exec = infinite.
        if checks_to_exec>0:
            checks_to_exec = checks_to_exec-1
        LaneLock: int = await read_axi_int(axil_master=axil_master,addr=baseaddr+dbe_mm.ADDR_JESD_TI_JMODE30_LANELOCK)
        assert LaneLock==expect_errors.expect_lane_lock[check_number],f"check_number = {check_number} LaneLock = {hex(LaneLock)} expect_lane_lock = {hex(expect_errors.expect_lane_lock[check_number])} Unexpected LaneLock State"
        FrameLock = await read_axi_int(axil_master=axil_master,addr=baseaddr+dbe_mm.ADDR_JESD_TI_JMODE30_FRAMELOCK)
        assert FrameLock==expect_errors.expect_frame_lock[check_number],f"check_number = {check_number} FrameLock = {hex(FrameLock)} expect_frame_lock = {hex(expect_errors.expect_frame_lock[check_number])} UnexpectedFrameLock State"
        dut._log.info(f"JESD Status Check: Lane Lock = {hex(LaneLock)} Frame Lock = {hex(FrameLock)}")
        FrameCRCErr = await read_axi_int(axil_master=axil_master,addr=baseaddr+dbe_mm.ADDR_JESD_TI_JMODE30_FRAMECRCERROR)     
        assert FrameCRCErr==expect_errors.expect_crcerr[check_number],f"check_number = {check_number} FrameCRCErr = {hex(FrameCRCErr)} expect_CRC = {hex(expect_errors.expect_crcerr[check_number])} Unexpected FrameCRCErr State"
        # Ack those Errors as Processed
        await write_axi_int(axil_master=axil_master,addr=baseaddr+dbe_mm.ADDR_JESD_TI_JMODE30_FRAMECRCERROR, data=FrameCRCErr)

        FrameBITErr = await read_axi_int(axil_master=axil_master,addr=baseaddr+dbe_mm.ADDR_JESD_TI_JMODE30_FRAMEBITERROR)
        assert FrameBITErr==expect_errors.expect_biterr[check_number],f"check_number = {check_number} FrameBITErr = {hex(FrameBITErr)} expect_biterr = {hex(expect_errors.expect_biterr[check_number])} Unexpected FrameBITErr State"
        # Ack those Errors as Processed
        await write_axi_int(axil_master=axil_master,addr=baseaddr+dbe_mm.ADDR_JESD_TI_JMODE30_FRAMEBITERROR,data=FrameBITErr)



        # we never expect Fifo overflow/underflow
        LfifoOVFErr = await read_axi_int(axil_master=axil_master,addr=baseaddr+dbe_mm.ADDR_JESD_TI_JMODE30_LANEFIFOOVF)
        assert LfifoOVFErr==0,"Unexpected Lane FIFO overflow"
        LfifoUFErr = await read_axi_int(axil_master=axil_master,addr=baseaddr+dbe_mm.ADDR_JESD_TI_JMODE30_LANEFIFOUF)
        assert LfifoUFErr==0,"Unexpected Lane FIFO overflow"

        JESDParseErr = await read_axi_int(axil_master=axil_master,addr=baseaddr+dbe_mm.ADDR_JESD_TI_JMODE30_JESDPARSEERRORS)
        assert JESDParseErr==expect_errors.expect_jesderr[check_number],f"check_number = {check_number} JESDParseErr = {hex(JESDParseErr)} expect_jesd = {hex(expect_errors.expect_jesderr[check_number])} Unexpected JESDParseErr State"
        # Ack those Errors as Processed
        await write_axi_int(axil_master,baseaddr+dbe_mm.ADDR_JESD_TI_JMODE30_JESDPARSEERRORS, JESDParseErr)

        fifocount =[0,0,0,0,0,0,0,0]
        for lane in range(0,8):
            fifoaddress:int = baseaddr+dbe_mm.ADDR_JESD_TI_JMODE30_LANEFIFO + 4*lane
            fifocount[lane] = await read_axi_int(axil_master=axil_master,addr=fifoaddress)
            dut._log.info(f"Lane {lane} Fifo Count = {fifocount[lane]}")
        check_number: int = check_number + 1
    dut._log.info(f"AXI Status Check Ending")


async def set_input_processor_settings(axil_master,dut,input_mapping,c_num_input_processors=2,length_of_second=200000000):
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
    dut._log.info(f"set_input_processor_settings: Configuring Input Processor")
    c_input_samples_wide    : int = 40
    c_out_packet_size       : int = 7  
    c_sample_Width          : int = 12
    c_output_samples_wide   : int = 16
    c_jesd_input_mux_cnt    : int = 1
    c_input_processor_cnt   : int = c_num_input_processors
    c_mult_frame_phase      : list[int] = (c_jesd_input_mux_cnt*c_input_processor_cnt)*[16]
    c_datasamples_in_packet : int = (2**c_out_packet_size)*c_input_samples_wide
    c_length_of_second      : int = length_of_second # cycles in a second, frame clock is 200MHz
    c_delay_time            : list[int] = (c_input_processor_cnt)*[length_of_second-40]
    c_stream_base           : int = 0xDEADBE00
    c_sync_sample           : list[int] = c_input_processor_cnt*[0]
    for idx in range(c_input_processor_cnt):
        dut._log.info(f"set_input_processor_settings:Configuring Mux Control")
        a_to_write_aximm = dbe_mm.ADDR_DBE_PROTO_TOP_DBE_INPUT_PROCESSOR+dbe_mm.ADDR_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_0_MUXCONTROL + ((dbe_mm.ADDR_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_1_MUXCONTROL - dbe_mm.ADDR_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_0_MUXCONTROL)*idx)
        d_to_write_aximm = 0 
        await write_axi_int(axil_master,a_to_write_aximm,d_to_write_aximm)
    
    # configure IQ Message Resizers
    for idx in range(c_input_processor_cnt//2):
        dut._log.info(f"set_input_processor_settings: Configuring Message Resizers")
        a_to_write_aximm = dbe_mm.ADDR_DBE_PROTO_TOP_DBE_INPUT_PROCESSOR+dbe_mm.ADDR_DBE_INPUT_PROCESSOR_IQ_MESSAGE_RESIZER_0_MESSAGESIZE + ((dbe_mm.ADDR_DBE_INPUT_PROCESSOR_IQ_MESSAGE_RESIZER_1_MESSAGESIZE - dbe_mm.ADDR_DBE_INPUT_PROCESSOR_IQ_MESSAGE_RESIZER_0_MESSAGESIZE)*idx)
        d_to_write_aximm = c_datasamples_in_packet
        await write_axi_int(axil_master,a_to_write_aximm,d_to_write_aximm)
        a_to_write_aximm = dbe_mm.ADDR_DBE_PROTO_TOP_DBE_INPUT_PROCESSOR+dbe_mm.ADDR_DBE_INPUT_PROCESSOR_IQ_MESSAGE_RESIZER_0_INPUTMAPPING + ((dbe_mm.ADDR_DBE_INPUT_PROCESSOR_IQ_MESSAGE_RESIZER_1_INPUTMAPPING - dbe_mm.ADDR_DBE_INPUT_PROCESSOR_IQ_MESSAGE_RESIZER_0_INPUTMAPPING)*idx)
        d_to_write_aximm = input_mapping[idx]
        await write_axi_int(axil_master,a_to_write_aximm,d_to_write_aximm)
    

    for idx in range(c_input_processor_cnt):
        dut._log.info(f"set_input_processor_settings: Configuring Main Input Processor settings")
        a_to_write_aximm = dbe_mm.ADDR_DBE_PROTO_TOP_DBE_INPUT_PROCESSOR+dbe_mm.ADDR_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_0_JESD_INPUT_PROCESSOR+(dbe_mm.ADDR_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_1_JESD_INPUT_PROCESSOR- dbe_mm.ADDR_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_0_JESD_INPUT_PROCESSOR)*idx
        d_to_write_aximm = c_length_of_second
        dut._log.info(f"set_input_processor_settings: Setting Length of Second Register 0x{a_to_write_aximm+dbe_mm.ADDR_JESD_INPUT_PROCESSOR_WITH_AXIMM_LENGTH_OF_SECOND:0>8X} to 0x{d_to_write_aximm:0>8X}")
        await write_axi_int(axil_master,a_to_write_aximm+dbe_mm.ADDR_JESD_INPUT_PROCESSOR_WITH_AXIMM_LENGTH_OF_SECOND,d_to_write_aximm)

        d_to_write_aximm = c_delay_time[idx]
        dut._log.info(f"set_input_processor_settings: Setting SecondDelay Register 0x{a_to_write_aximm+dbe_mm.ADDR_JESD_INPUT_PROCESSOR_WITH_AXIMM_LENGTH_OF_SECOND:0>8X} to 0x{d_to_write_aximm:0>8X}")
        await write_axi_int(axil_master,a_to_write_aximm+dbe_mm.ADDR_JESD_INPUT_PROCESSOR_WITH_AXIMM_SECOND_DELAY_TIME,d_to_write_aximm)

        d_to_write_aximm = c_stream_base + idx
        await write_axi_int(axil_master,a_to_write_aximm+dbe_mm.ADDR_JESD_INPUT_PROCESSOR_WITH_AXIMM_STREAM_NUMBER,d_to_write_aximm)

        
        #configure for +1 second from current time, we'll loop until 0.5 of a second before starting channel in the channel start code
        d_to_write_aximm = 0x12345678
        await write_axi_int(axil_master,a_to_write_aximm+dbe_mm.ADDR_JESD_INPUT_PROCESSOR_WITH_AXIMM_EPOCH_SEC,d_to_write_aximm)


        # sync sample is set to 0 for now.

        d_to_write_aximm = c_sync_sample[idx]
        await write_axi_int(axil_master,a_to_write_aximm+dbe_mm.ADDR_JESD_INPUT_PROCESSOR_WITH_AXIMM_SYNC_SAMPLE_COUNT,d_to_write_aximm)

async def send_start_input_proc_cmd(axil_master,dut,EnableBlock,input_proc_num:int,fpga_chan_num:int,channel_change:bool,pps_sync:bool,delay_mux:int):
    if fpga_chan_num>=(2**dbe_mm.JESD_INPUT_PROCESSOR_WITH_AXIMM_STARTCHANNEL_REG_FPGA_CHANNEL_NUM_WIDTH):
        raise AssertionError
    dtemp = fpga_chan_num
    if EnableBlock:
        dtemp = dtemp + 32768
    if channel_change:
        dtemp = dtemp + 2**dbe_mm.JESD_INPUT_PROCESSOR_WITH_AXIMM_STARTCHANNEL_REG_CHANNEL_CHANGING_FLAG_OFFSET
    if pps_sync:
        dtemp = dtemp + 2**dbe_mm.JESD_INPUT_PROCESSOR_WITH_AXIMM_STARTCHANNEL_REG_PPS_SYNC_REQ_OFFSET
    if delay_mux>=(2**dbe_mm.JESD_INPUT_PROCESSOR_WITH_AXIMM_STARTCHANNEL_REG_DELAY_MUX_REG_WIDTH):
        raise AssertionError
    dtemp = dtemp + delay_mux*(2**dbe_mm.JESD_INPUT_PROCESSOR_WITH_AXIMM_STARTCHANNEL_REG_DELAY_MUX_REG_OFFSET)
    a_to_write_aximm = dbe_mm.ADDR_DBE_PROTO_TOP_DBE_INPUT_PROCESSOR+ dbe_mm.ADDR_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_0_JESD_INPUT_PROCESSOR+(dbe_mm.ADDR_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_1_JESD_INPUT_PROCESSOR-dbe_mm.ADDR_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_0_JESD_INPUT_PROCESSOR)*input_proc_num; 
    await write_axi_int(axil_master,dbe_mm.ADDR_JESD_INPUT_PROCESSOR_WITH_AXIMM_STARTCHANNEL_REG+a_to_write_aximm,dtemp)

async def enable_jesd(axil_master,dut,baseaddr,sysrefdelay,bitrev,delaydata):
    dut._log.info(f"Disabling JESD at 0x{baseaddr:0>8X}")
    data_to_write = [sysrefdelay]
    # Initially ensure that jesd is disabled.
    await write_axi_int(axil_master,baseaddr+dbe_mm.ADDR_JESD_TI_JMODE30_JESDCONTROL,data_to_write[0])
    data_to_write = [sysrefdelay + (2**31) + bitrev*(2**28) + delaydata*(2**27)]
    dut._log.info(f"Enabling JESD at 0x{baseaddr:0>8X} with 0x{data_to_write[0]:0>8X}")
    # Enable JESD with the asked for Sysref Delay
    await write_axi_int(axil_master,baseaddr+dbe_mm.ADDR_JESD_TI_JMODE30_JESDCONTROL,data_to_write[0])

async def start_AXIS_MM_capture(axil_master,dut,ram_to_enable,bytes_to_capture,address):
    if ram_to_enable==0:
        baseaddr = dbe_mm.ADDR_DBE_PROTO_TOP_DATACOLLECTOR+dbe_mm.ADDR_AXIMM_DATACOLLECTOR_DDR_AXIS_MM_I
    else:
        baseaddr = dbe_mm.ADDR_DBE_PROTO_TOP_DATACOLLECTOR+dbe_mm.ADDR_AXIMM_DATACOLLECTOR_DDR_AXIS_MM_Q
    temp=0
    if bytes_to_capture>=2**32:
        raise AssertionError
    await write_axi_int(axil_master,baseaddr+dbe_mm.ADDR_AXIS_TO_AXIMM_CMD_ADDR,address)
    await write_axi_int(axil_master,baseaddr+dbe_mm.ADDR_AXIS_TO_AXIMM_CMD_ADDR+4,0)
    await write_axi_int(axil_master,baseaddr+dbe_mm.ADDR_AXIS_TO_AXIMM_CMD_LEN,bytes_to_capture)
    await write_axi_int(axil_master,baseaddr+dbe_mm.ADDR_AXIS_TO_AXIMM_CMD_LEN+4,0)
    cmd_flags = dbe_mm.AXIS_TO_AXIMM_CMD_CONTROL_R_BUSY
    await write_axi_int(axil_master,baseaddr+dbe_mm.ADDR_AXIS_TO_AXIMM_CMD_CONTROL,cmd_flags)
    dut._log.info(f'start_AXIS_MM_capture: Capture Started on Ram {ram_to_enable}')

async def set_nci_settings(axil_master,dut,baseaddr,nci_offset,nci_func,use_axis,use_aximm,frames_per_output):
    await write_axi_int(axil_master,baseaddr+dbe_mm.ADDR_DSP_NCI_SPEC_ANALYZER_OFFSET,nci_offset)
    temp_slv = nci_func%(dbe_mm.DSP_NCI_SPEC_ANALYZER_NCI_MODE_FUNCTION_SELECT)
    if use_axis:
        temp_slv = temp_slv + dbe_mm.DSP_NCI_SPEC_ANALYZER_NCI_MODE_AXIS_ENABLE
    if use_aximm:
        temp_slv = temp_slv + dbe_mm.DSP_NCI_SPEC_ANALYZER_NCI_MODE_AXIMM_ENABLE
    temp_slv = temp_slv + ((frames_per_output<<dbe_mm.DSP_NCI_SPEC_ANALYZER_NCI_MODE_FFT_FRAMES_PER_OUTPUT_OFFSET) & dbe_mm.DSP_NCI_SPEC_ANALYZER_NCI_MODE_FFT_FRAMES_PER_OUTPUT)
    await write_axi_int(axil_master,baseaddr+dbe_mm.ADDR_DSP_NCI_SPEC_ANALYZER_NCI_MODE,temp_slv)

async def get_nci_aximm_data(axil_master,dut,baseaddr,words_to_read,aximm_poll_rate,file_path):
    # words to read are in 32-bit words
    # AXImm_poll_rate is in testbench ns
    data_out = np.zeros(words_to_read)
    next_idx = 0
    while words_to_read>0:
        dut._log.info(f"Probing for NCI data")
        fifo_count_temp = await read_axi_int(axil_master,baseaddr+dbe_mm.ADDR_DSP_NCI_SPEC_ANALYZER_NCI_DATA_FIFO+dbe_mm.ADDR_AXIMM_FIFO_FPGA_TO_SW_FIFO_COUNT)
        if fifo_count_temp>0:
            dut._log.info(f'get_nci_aximm_data: Starting read of {fifo_count_temp} words from AXIMM FIFO Total Words read {next_idx}/{words_to_read}')
        while fifo_count_temp>0 and words_to_read>0:
            if fifo_count_temp%10==0:
                dut._log.info(f'get_nci_aximm_data: Reading {fifo_count_temp} words from AXIMM FIFO Total Words read {next_idx}/{words_to_read}')
            data_out[next_idx] = await read_axi_int(axil_master,baseaddr+dbe_mm.ADDR_DSP_NCI_SPEC_ANALYZER_NCI_DATA_FIFO+dbe_mm.ADDR_AXIMM_FIFO_FPGA_TO_SW_FIFO_DATA)
            fifo_count_temp = fifo_count_temp-1
            next_idx = next_idx + 1
            words_to_read = words_to_read-1
            await Timer(time=Decimal(value=50), units="ns")
        await Timer(time=Decimal(value=aximm_poll_rate), units="ns")
    matdict = {}
    matdict['nci_data'] = data_out
    savemat(file_path, matdict)
    dut._log.info(f'get_nci_aximm_data: Save Complete to {file_path}')

async def save_data(dut,clksig,datasig,enablesig,readysig,tstartsig,keep_start,cells_to_save,file_path,name_of_data,bit_width=64,bus_mult=1):
    data_captured = 0
    data_out = np.zeros(cells_to_save,np.uint64)
    dut._log.info(f"Save_data: Capturing {cells_to_save} for {name_of_data}")
    while data_captured<cells_to_save:
        await FallingEdge(clksig)
        if enablesig.value==1 and readysig.value==1 and (tstartsig.value==0 or keep_start==1):
            dut._log.info(f"Save_data: Captured {data_captured} of {cells_to_save} for {name_of_data}")
            #because the bus could be very large we need to decode the data as numpy doesn't do arbitrary width integers
            for widx in range(bus_mult):
                temp_data = (datasig.value>>(widx*bit_width))%(2**bit_width)
                data_out[data_captured] = temp_data
                data_captured = data_captured + 1
    matdict = {}
    matdict[name_of_data] = data_out
    savemat(file_path, matdict)
    dut._log.info(f'save_data: Save Complete to {file_path}')    

async def read_file_ddr(axil_master,dut,ram_to_test,bytes_to_read,filename):
    address_to_read = 0
    with open(filename,"wb") as f:
        while bytes_to_read>0:
            dut._log.info(f"read_file_ddr: Read of DDR {ram_to_test} to {filename} address = {address_to_read}!")
            if bytes_to_read>2**7:
                bytes_in_burst = 2**7
            else:
                bytes_in_burst = bytes_to_read
            data = await read_axif_bank(dut,axil_master,address_to_read, bytes_to_read, ram_to_test)
            address_to_read = address_to_read + bytes_in_burst
            bytes_to_read = bytes_to_read - bytes_in_burst
            f.write(data)
    dut._log.info(f"read_file_ddr: Read of DDR {ram_to_test} to {filename} complete!")