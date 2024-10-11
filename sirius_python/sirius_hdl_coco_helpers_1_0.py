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
    multilane_obj[0].jesd_adcdata_to_66(adc_data[0::8],params.inject_bit_error[0])
    multilane_obj[1].jesd_adcdata_to_66(adc_data[2::8],params.inject_bit_error[1])
    multilane_obj[2].jesd_adcdata_to_66(adc_data[4::8],params.inject_bit_error[2])
    multilane_obj[3].jesd_adcdata_to_66(adc_data[6::8],params.inject_bit_error[3])
    multilane_obj[4].jesd_adcdata_to_66(adc_data[1::8],params.inject_bit_error[4])
    multilane_obj[5].jesd_adcdata_to_66(adc_data[3::8],params.inject_bit_error[5])
    multilane_obj[6].jesd_adcdata_to_66(adc_data[5::8],params.inject_bit_error[6])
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
