# cocotb_jesd_ti_jmode30_1_0.py (extended)
import typing
import cocotb
from vcst.utils import set_top_level, parameterize_test
from cocotb.result import TestSuccess, TestFailure
from cocotb.triggers import FallingEdge, RisingEdge,Timer,First,with_timeout
from cocotb.clock import Clock
from cocotbext.axi import AxiLiteBus, AxiLiteMaster
import os
import numpy as np
import math
import jesd_mode30_bfm_1_0 as jesd_bfm
from decimal import Decimal
from dataclasses import dataclass


@dataclass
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

async def reset_dut(resetsig,clksig,duration_ns) -> None:
    resetsig._log.debug("Reset Asserted")
    resetsig.value = 1
    await Timer(duration_ns, units="ns")
    await RisingEdge(clksig)
    resetsig.value = 0
    resetsig._log.debug("Reset complete")

def data_available_multi_lane(multilane_obj) -> bool:
    dataavailable = True
    for lane in multilane_obj:
        dataavailable = dataavailable and lane.lane_data_available()
    return dataavailable

async def gen_jesd_data(multilane_obj,sig_data_from_phy,sig_data_from_phy_valid,sig_sys_ref,dut_phy_clk,dut_phy_reset) -> None:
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
    while data_available_multi_lane(multilane_obj):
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
    

    
async def check_jesd_data(j204_rx_clk,j204c_rx_avst_data,j204c_rx_avst_valid,j204c_link_ready,j204c_rx_cmd_valid,params:jesd_check_params) -> int:
    # first we want to look for the link ready signal to rise high
    t1 = RisingEdge(signal=j204c_link_ready)
    t2 = Timer(time=Decimal(value=500), units='us') # we should see link ready in 500uS, if not FAIL
    await First(t1, t2)
    assert j204c_link_ready.value==1, "Expected J204C Link ready in less than 500uS"
    # now that the link is ready, we should be able to wait until a Rising edge of the rx_cmd_valid signal
    t1 = RisingEdge(signal=j204c_rx_cmd_valid)
    t2 = Timer(time=Decimal(value=10), units='us')
    await First(t1, t2)
    await FallingEdge(signal=j204_rx_clk)
    frame_cnt = 0
    assert j204c_rx_cmd_valid.value==1, "A CMD valid should occur within 32 clocks of the link ready but no Rising edge was detected"
    assert j204c_rx_avst_valid.value==1, "Data should be valid at this point!"

    # at this point we should be synchronized with a multi-frame, but we don't really know where in the data we are.
    # since that might change depending on lane delays...
    # let's go ahead and take our starting counter from the actual data
    counter_value = j204c_rx_avst_data.value % (2**12)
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
            data_to_check = (j204c_rx_avst_data.value//(2**(12*sampleidx))) % (2**12)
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

async def read_axi_int(axil_master,addr:int,size:int=4) -> int:
    axi_temp_data = await axil_master.read(addr, size)
    return int.from_bytes(axi_temp_data.data, "little")

async def write_axi_int(axil_master,addr,data,size=4) -> None:
    await axil_master.write(addr, data.to_bytes(size,'little'))


async def jesd_axi_status_check(axil_master,dut,checks_to_exec,expect_errors:jesd_check_params) -> None:
    # we need to read all the registers every 100us or so.

    # When this is called we will first wait for the lane locks to be valid
    # we'll just spam read the lane lock and then framelock registers
    LaneLock = await read_axi_int(axil_master,dut.ctb_JESD_TI_JMODE30_LANELOCK_ADDR.value)
    if expect_errors.start_expect_lane_lock==2:
        # when we expect lane lock, we just delay until lane lock actually occurs
        while LaneLock!=255:
            LaneLock = await read_axi_int(axil_master,dut.ctb_JESD_TI_JMODE30_LANELOCK_ADDR.value)
            dut._log.info(f"LOOP LaneLock = {LaneLock}")
    elif expect_errors.start_expect_lane_lock==1:
        assert LaneLock==255,"Lanes Not Locked, when we expected Lane Lock"
    else:
        assert LaneLock!=255,"Lanes Locked, when we didn't expect Lane Lock"

    FrameLock=await read_axi_int(axil_master=axil_master,addr=dut.ctb_JESD_TI_JMODE30_FRAMELOCK_ADDR.value)
    if expect_errors.start_expect_framelock==2:
        # when we expect Frame lock, we just delay until Frame lock actually occurs
        while FrameLock!=255:
            FrameLock=await read_axi_int(axil_master=axil_master,addr=dut.ctb_JESD_TI_JMODE30_FRAMELOCK_ADDR.value)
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
        LaneLock: int = await read_axi_int(axil_master=axil_master,addr=dut.ctb_JESD_TI_JMODE30_LANELOCK_ADDR.value)
        assert LaneLock==expect_errors.expect_lane_lock[check_number],f"check_number = {check_number} LaneLock = {hex(LaneLock)} expect_lane_lock = {hex(expect_errors.expect_lane_lock[check_number])} Unexpected LaneLock State"
        FrameLock = await read_axi_int(axil_master=axil_master,addr=dut.ctb_JESD_TI_JMODE30_FRAMELOCK_ADDR.value)
        assert FrameLock==expect_errors.expect_frame_lock[check_number],f"check_number = {check_number} FrameLock = {hex(FrameLock)} expect_frame_lock = {hex(expect_errors.expect_frame_lock[check_number])} UnexpectedFrameLock State"
        dut._log.info(f"JESD Status Check: Lane Lock = {hex(LaneLock)} Frame Lock = {hex(FrameLock)}")
        FrameCRCErr = await read_axi_int(axil_master=axil_master,addr=dut.ctb_JESD_TI_JMODE30_FRAMECRCERROR_ADDR.value)     
        assert FrameCRCErr==expect_errors.expect_crcerr[check_number],f"check_number = {check_number} FrameCRCErr = {hex(FrameCRCErr)} expect_CRC = {hex(expect_errors.expect_crcerr[check_number])} Unexpected FrameCRCErr State"
        # Ack those Errors as Processed
        await write_axi_int(axil_master=axil_master,addr=dut.ctb_JESD_TI_JMODE30_FRAMECRCERROR_ADDR.value, data=FrameCRCErr)

        FrameBITErr = await read_axi_int(axil_master=axil_master,addr=dut.ctb_JESD_TI_JMODE30_FRAMEBITERROR_ADDR.value)
        assert FrameBITErr==expect_errors.expect_biterr[check_number],f"check_number = {check_number} FrameBITErr = {hex(FrameBITErr)} expect_biterr = {hex(expect_errors.expect_biterr[check_number])} Unexpected FrameBITErr State"
        # Ack those Errors as Processed
        await write_axi_int(axil_master=axil_master,addr=dut.ctb_JESD_TI_JMODE30_FRAMEBITERROR_ADDR.value,data=FrameBITErr)



        # we never expect Fifo overflow/underflow
        LfifoOVFErr = await read_axi_int(axil_master=axil_master,addr=dut.ctb_JESD_TI_JMODE30_LANEFIFOOVF_ADDR.value)
        assert LfifoOVFErr==0,"Unexpected Lane FIFO overflow"
        LfifoUFErr = await read_axi_int(axil_master=axil_master,addr=dut.ctb_JESD_TI_JMODE30_LANEFIFOUF_ADDR.value)
        assert LfifoUFErr==0,"Unexpected Lane FIFO overflow"

        JESDParseErr = await read_axi_int(axil_master=axil_master,addr=dut.ctb_JESD_TI_JMODE30_JESDPARSEERRORS_ADDR.value)
        assert JESDParseErr==expect_errors.expect_jesderr[check_number],f"check_number = {check_number} JESDParseErr = {hex(JESDParseErr)} expect_jesd = {hex(expect_errors.expect_jesderr[check_number])} Unexpected JESDParseErr State"
        # Ack those Errors as Processed
        await write_axi_int(axil_master,dut.ctb_JESD_TI_JMODE30_JESDPARSEERRORS_ADDR.value, JESDParseErr)

        fifocount =[0,0,0,0,0,0,0,0]
        for lane in range(0,8):
            fifoaddress:int = dut.ctb_JESD_TI_JMODE30_LANEFIFO_ADDR.value + 4*lane
            fifocount[lane] = await read_axi_int(axil_master=axil_master,addr=fifoaddress)
            dut._log.info(f"Lane {lane} Fifo Count = {fifocount[lane]}")
        check_number: int = check_number + 1
    dut._log.info(f"AXI Status Check Ending")
        
        

        
@cocotb.coroutine
async def jesd_test(dut,params_list:list[jesd_check_params]):
    enable_cnt = 0
    axil_master = AxiLiteMaster(AxiLiteBus.from_prefix(entity=dut, prefix="aximm"),
                                dut.aximm_clk,
                                dut.i_aximm_reset)
    cocotb.start_soon(reset_dut(resetsig=dut.i_aximm_reset,clksig=dut.aximm_clk, duration_ns=500))
    cocotb.start_soon(reset_dut(resetsig=dut.i_phy_clk_reset,clksig=dut.phy_clk, duration_ns=1000))
    cocotb.start_soon(reset_dut(resetsig=dut.i_jesd_reset,clksig=dut.j204_rx_clk, duration_ns=1500))
    await Timer(time=Decimal(value=200), units="ns")
    dut._log.info(f"AXIMM Reset = {dut.i_aximm_reset.value}")
    dut._log.info(f"Phy Reset = {dut.i_phy_clk_reset.value}")
    dut._log.info(f"JESD Reset = {dut.i_jesd_reset.value}")
    await FallingEdge(dut.i_jesd_reset)
    await Timer(time=Decimal(value=1500), units="ns")

    
    dut._log.info(f"AXIMM Reset = {dut.i_aximm_reset.value}")
    dut._log.info(f"Phy Reset = {dut.i_phy_clk_reset.value}")
    dut._log.info(f"JESD Reset = {dut.i_jesd_reset.value}")
    for params in params_list:
        dut._log.info(f"TestConfig # {enable_cnt} Beginning Test")
        multilane_obj:list[typing.Any] = []
        #lanedelta = [0,0,0,0,0,0,0,0]
        for lidx in range(8):
            multilane_obj.append(jesd_bfm.jesd_mode30_lane_class(params.lanedelta[lidx],params.bit_slips[lidx]))
        adc_data_to_transmit: int = params.adc_samples_to_transmit
        adc_data = np.mod(np.arange(0,adc_data_to_transmit),4096)
        adc_data: np.ndarray[typing.Any, np.dtype[np.int64]] = np.where(adc_data>2047,adc_data-4096,adc_data) # Convert to signed data between -2048 to 2047

        # Add some data to the queues
        dut._log.debug("Lane0")
        multilane_obj[0].jesd_adcdata_to_66(adc_data[0::8],params.inject_bit_error[0])
        for widx in range(128):
            dut._log.debug(hex(multilane_obj[0].data_to_transmit[widx]))
        multilane_obj[1].jesd_adcdata_to_66(adc_data[2::8],params.inject_bit_error[1])
        dut._log.debug("Lane1")
        for widx in range(128):
            dut._log.debug(hex(multilane_obj[1].data_to_transmit[widx]))
        multilane_obj[2].jesd_adcdata_to_66(adc_data[4::8],params.inject_bit_error[2])
        dut._log.debug("Lane2")
        for widx in range(128):
            dut._log.debug(hex(multilane_obj[2].data_to_transmit[widx]))
        multilane_obj[3].jesd_adcdata_to_66(adc_data[6::8],params.inject_bit_error[3])
        dut._log.debug("Lane3")
        for widx in range(128):
            dut._log.debug(hex(multilane_obj[3].data_to_transmit[widx]))
        multilane_obj[4].jesd_adcdata_to_66(adc_data[1::8],params.inject_bit_error[4])
        dut._log.debug("Lane4")
        for widx in range(128):
            dut._log.debug(hex(multilane_obj[4].data_to_transmit[widx]))
        multilane_obj[5].jesd_adcdata_to_66(adc_data[3::8],params.inject_bit_error[5])
        dut._log.debug("Lane5")
        for widx in range(128):
            dut._log.debug(hex(multilane_obj[5].data_to_transmit[widx]))
        multilane_obj[6].jesd_adcdata_to_66(adc_data[5::8],params.inject_bit_error[6])
        dut._log.debug("Lane6")
        for widx in range(128):
            dut._log.debug(hex(multilane_obj[6].data_to_transmit[widx]))
        multilane_obj[7].jesd_adcdata_to_66(adc_data[7::8],params.inject_bit_error[7])
        dut._log.debug("Lane7")
        for widx in range(128):
            dut._log.debug(hex(multilane_obj[7].data_to_transmit[widx]))

        gendata_ss = cocotb.start_soon(coro=gen_jesd_data(multilane_obj=multilane_obj,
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
        await axil_master.write(address=dut.ctb_JESD_TI_JMODE30_JESDCONTROL_ADDR.value, data=data_to_write.to_bytes(4,'little'))
        axi_temp_data = await read_axi_int(axil_master=axil_master,addr=dut.ctb_JESD_TI_JMODE30_JESDCONTROL_ADDR.value)
        dut._log.info(f"JESD Control Address = {dut.ctb_JESD_TI_JMODE30_JESDCONTROL_ADDR.value}  Data = {hex(axi_temp_data)}")
        data_to_write = 2**31
        await axil_master.write(address=dut.ctb_JESD_TI_JMODE30_JESDCONTROL_ADDR.value, data=data_to_write.to_bytes(4,'little'))
        axi_temp_data = await read_axi_int(axil_master=axil_master,addr=dut.ctb_JESD_TI_JMODE30_JESDCONTROL_ADDR.value)
        dut._log.info(f"JESD Control Address = {dut.ctb_JESD_TI_JMODE30_JESDCONTROL_ADDR.value}  Data = {hex(axi_temp_data)}")
        
        dut._log.info(f"Checking initial status, with expected CRC errors")

        dut._log.info(f"Checking initial status, with no expected CRC errors")
        cocotb.start_soon(coro=jesd_axi_status_check(axil_master=axil_master,
                                                    dut=dut,
                                                    checks_to_exec=len(params.expect_frame_lock),
                                                    expect_errors=params))

        #done_datagen_datacheck = Combine(gendata_ss,checkdata_ss)
        #max_time=Timer(5, units="ms")
        Samples_processed=await with_timeout(trigger=checkdata_ss,timeout_time=100,timeout_unit='ms')
        unchecked_samples = 0
        while dut.o_j204c_link_ready.value==1:
            unchecked_samples: int = unchecked_samples + 1
            await FallingEdge(dut.j204_rx_clk)

        dut._log.info(f"TestConfig # {enable_cnt} Samples Sent {adc_data_to_transmit}  Samples Received {Samples_processed} unchecked_samples {unchecked_samples}")

        assert Samples_processed>0,"Samples Processed =0?"
        # Clear the JESD Enable
        data_to_write = 0 
        await axil_master.write(address=dut.ctb_JESD_TI_JMODE30_JESDCONTROL_ADDR.value, data=data_to_write.to_bytes(4,'little'))
        await Timer(time=Decimal(2000), units="ns")
        assert dut.o_j204c_rx_avst_valid.value==0,f"Data Valid expected to be 0 after JESD disable"
        assert dut.o_j204c_link_ready.value==0,f"Link Ready expected to be 0 after JESD disable"


    #raise TestFailure(f"Counter value did not reset to 0.")
    raise TestSuccess("Test passed.")

# The default expect errors configures to wait for Lane Lock and also to expect a CRC error on first check

expect_lane_lock:list[int] = []
expect_crcerr:list[int] = []
for idx in range(0,32):
    expect_lane_lock.append(int(255))
    expect_crcerr.append(int(0))
expect_frame_lock:list[int]=expect_lane_lock.copy()

expect_biterr:list[int] = expect_crcerr.copy()
expect_jesderr:list[int] = expect_crcerr.copy()
# we expect CRC error initially.
expect_crcerr[0] = 255


adc_samples_expected = 128000
adc_samples_to_transmit:int = 160000
samples_to_not_check:list[int] = []
not_ready_samples:list[int] = []
inject_bit_error: list[list[int]] = [[-1],[-1],[-1],[-1],[-1],[-1],[-1],[-1]]
bit_slips:list[list[int]]=[[],[],[],[],[],[],[],[]]
lanedelta = [0,0,0,0,0,0,0,0]
params=jesd_check_params(2,2,expect_lane_lock,expect_frame_lock,expect_crcerr,expect_biterr,expect_jesderr,adc_samples_expected,samples_to_not_check,not_ready_samples,inject_bit_error,bit_slips,lanedelta,adc_samples_to_transmit)

parameterize_test(jesd_test,"All_Lanes_Aligned",[params])

expect_biterr_pos: list[int] = expect_biterr.copy()
expect_biterr_pos[0] = 254
lanedelta_pos = [0,1,2,3,4,5,6,7]
params_errors_pos=jesd_check_params(2,2,expect_lane_lock,expect_frame_lock,expect_crcerr,expect_biterr_pos,expect_jesderr,adc_samples_expected,samples_to_not_check,not_ready_samples,inject_bit_error,bit_slips,lanedelta_pos,adc_samples_to_transmit)

parameterize_test(jesd_test,"PositiveOffset",[params_errors_pos])

expect_biterr_neg: list[int] = expect_biterr.copy()
expect_biterr_neg[0] = 244
lanedelta_neg: list[int] = [0,-1,-2,-3,-4,-5,-6,-7]
params_errors_neg=jesd_check_params(2,2,expect_lane_lock,expect_frame_lock,expect_crcerr,expect_biterr_neg,expect_jesderr,adc_samples_expected,samples_to_not_check,not_ready_samples,inject_bit_error,bit_slips,lanedelta_neg,adc_samples_to_transmit)
parameterize_test(jesd_test,"NegativeOffset",[params_errors_neg])

expect_biterr_big = expect_biterr.copy()
expect_biterr_big[0] = 174
lanedelta_big: list[int] = [00,20,40,60,80,100,120,140]
params_errors_big=jesd_check_params(2,2,expect_lane_lock,expect_frame_lock,expect_crcerr,expect_biterr_big,expect_jesderr,adc_samples_expected,samples_to_not_check,not_ready_samples,inject_bit_error,bit_slips,lanedelta_big,adc_samples_to_transmit)

parameterize_test(jesd_test,"Big_offsets",[params_errors_big])


# Configure to have a bit error in the stream in a data bit

bit_errors: list[list[int]] = [[132016],[-1],[-1],[-1],[-1],[-1],[-1],[-1]]
bit_slips: list[list[int]]= [[],[],[],[],[],[],[],[]]
lanedelta: list[int] = [0,0,0,0,0,0,0,0]
# 1 scrambled bit error, can cause multiple output bit errors, before the descrambler resyncs
# so we actually lose three ADC samples:
samples_to_not_check: list[int] = [67184,67208,67224]

expect_crcerr_bit: list[int] = expect_crcerr.copy()
expect_crcerr_bit[10]=1
param_bit = jesd_check_params(2,2,expect_lane_lock,expect_frame_lock,expect_crcerr_bit,expect_biterr,expect_jesderr,adc_samples_expected,samples_to_not_check,not_ready_samples,bit_errors,bit_slips,lanedelta,adc_samples_to_transmit)
parameterize_test(jesd_test,"Bit_Err_Data",[param_bit])


# Configure to have a bit error in the stream in the header
# These are indexed by lane number, bit_errors and bit_sleps are lists of ints
bit_errors: list[list[int]] = [[132065],[-1],[-1],[-1],[-1],[-1],[-1],[-1]]
bit_slips: list[list[int]]= [[],[],[],[],[],[],[],[]]
lanedelta: list[int] = [0,0,0,0,0,0,0,0]

samples_to_not_check: list[int] = []
not_ready_samples:list[int]= []
expect_crcerr_hbit: list[int] = expect_crcerr.copy()
expect_biterr_hbit: list[int] = expect_biterr.copy()
expect_jesderr_hbit: list[int] = expect_jesderr.copy()
expect_biterr_hbit[9]=1
#expect_crcerr_bit[9]=1
params = jesd_check_params(2,2,expect_lane_lock,expect_frame_lock,expect_crcerr_hbit,expect_biterr_hbit,expect_jesderr_hbit,adc_samples_expected,samples_to_not_check,not_ready_samples,bit_errors,bit_slips,lanedelta,adc_samples_to_transmit)
parameterize_test(jesd_test,"Bit_Err_Header",[params])




set_top_level(top_level="jesd_ti_jmode30_cocotb_1_0", top_level_type="entity", top_level_library="siriushdl")


