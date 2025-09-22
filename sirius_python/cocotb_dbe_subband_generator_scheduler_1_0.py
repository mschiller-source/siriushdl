#--------------------------------------------------------------------------------
#--
#-- Unit name:  cocotb_dbe_subband_generator_scheduler_1_0
#-- Created by: Matthew Schiller
#-- Created on: Jan 10, 2025
#-- Description: CoCoTB Testbench for subband generator scheduler
#
#--------------------------------------------------------------------------------
#--Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
#-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
#--------------------------------------------------------------------------------
import typing
import cocotb
from vcst.utils import set_top_level,parameterize_test
from cocotb.result import TestSuccess, TestFailure
from cocotb.triggers import Timer,RisingEdge,FallingEdge,with_timeout
from cocotbext.axi import AxiStreamBus,AxiLiteBus,AxiStreamSource,AxiStreamSink,AxiLiteMaster,AxiStreamFrame
from decimal import Decimal
from sirius_python.sirius_hdl_coco_helpers_1_0 import reset_dut,sg_sched_params,release_axi_reset,sg_sched_subband_config
from sirius_python.cocotb_subband_generator_helpers import gen_header_word,subband_config_write,start_scheduler
from sirius_python.sirius_mmap import dbe_proto_top_consts as dbe_mm
import logging
import itertools

async def check_sg_sched_data(dut,axis_sink,test_config:sg_sched_params,sinkid:int):
    idx:int = 0
    # We expect more packets
    packetidx:int = 0
    sample_count = test_config.init_sample_count # initialize the sample count to a non-zero value, that is a multiple of 16.
    input_packet_size = test_config.packet_size * test_config.samples_per_dword 
    link_valid = 0
    cc_flag = 1
    bytes_per_word = (test_config.samples_per_dword * 36)//8
    bnk_id = 0
    for idx in range(test_config.packets_to_check[sinkid]):
        # This loop loops over input packets, each subband should be a subset of the larger frame.
        #print(f"Bnkid={bnk_id} bank_id={test_config.bank_id} sample_count={sample_count} bnktimestamp={test_config.bank_timeswap}")
        if len(test_config.bank_id)>(bnk_id+1):
            if sample_count>=test_config.bank_timeswap[bnk_id+1]:
                bnk_id=bnk_id+1
                dut._log.info(f"Updating to new Settings for bnkid {bnk_id} at sample {sample_count}")
        for sbidx in range(len(test_config.subbandconfig_ifft[bnk_id][sinkid].stream_num)):
            frame=await axis_sink.recv()
            # stream number replaces the lowest 12-bits
            sb_stream_num =  test_config.subbandconfig_ifft[bnk_id][sinkid].stream_num[sbidx]
            stream_number = (3735928559&0xFFFFF000) + (sb_stream_num&0xFFF)
            expected_header_int = gen_header_word( sample_count=sample_count,
                                            samples_per_packet=2**(test_config.subbandconfig_ifft[bnk_id][sinkid].ifft_size[sbidx]),
                                            fft_scale_schedule=0,
                                            link_valid=link_valid,
                                            cc_flag=cc_flag,
                                            stream_number=stream_number,
                                            ifft_scale_sched=test_config.subbandconfig_ifft[bnk_id][sinkid].ifft_scale_sched[sbidx],
                                            ifft_size=test_config.subbandconfig_ifft[bnk_id][sinkid].ifft_size[sbidx],
                                            postifft_gain=test_config.subbandconfig_ifft[bnk_id][sinkid].postifftgain[sbidx],
                                            nco_freq=test_config.subbandconfig_ifft[bnk_id][sinkid].ncofreq[sbidx],
                                            nco_phase=test_config.subbandconfig_ifft[bnk_id][sinkid].ncophase[sbidx],
                                            nco_dither=test_config.subbandconfig_ifft[bnk_id][sinkid].nco_dither[sbidx],
                                            subband_center=test_config.subbandconfig_ifft[bnk_id][sinkid].subband_center[sbidx],
                                            subband_overlap=test_config.subbandconfig_ifft[bnk_id][sinkid].subband_overlap[sbidx],
                                            final_gain=test_config.subbandconfig_ifft[bnk_id][sinkid].outputgain[sbidx],
                                            postifftdec=test_config.subbandconfig_ifft[bnk_id][sinkid].postifftdecimation[sbidx],
                                            ethquantise=test_config.subbandconfig_ifft[bnk_id][sinkid].ethquantize[sbidx])
            expected_header_bytes = expected_header_int.to_bytes(bytes_per_word,'little')
            message = frame.tdata
            assert len(message)==bytes_per_word*(2+((2**(test_config.subbandconfig_ifft[bnk_id][sinkid].ifft_size[sbidx]))//test_config.samples_per_dword)),f" Packet {packetidx} from {sinkid} using bankid {bnk_id} unexpected length"
            rcved_header = message[0:bytes_per_word]
            rcved_header_int = int.from_bytes(rcved_header,'little',signed=False)
            subband_start = test_config.subbandconfig_ifft[bnk_id][sinkid].subband_center[sbidx] - ((2**(test_config.subbandconfig_ifft[bnk_id][sinkid].ifft_size[sbidx]))//2)
            assert rcved_header==expected_header_bytes,f"pckidx = {packetidx} sbidx={sbidx} Sinkid={sinkid} sb_stream_num={sb_stream_num:#x} stream_number={stream_number:#x} Header not expected\n received {rcved_header_int:#x}\n expected {expected_header_int:#x}"

            # now we need to verify the data.   The data is a counting pattern with each counter 36 bits wide
            check_count = sample_count + subband_start
            for widx in range(1+((2**(test_config.subbandconfig_ifft[bnk_id][sinkid].ifft_size[sbidx]))//test_config.samples_per_dword)):
                expected_word_int:int = 0
                hex_to_check = message[(widx+1)*bytes_per_word:(widx+2)*bytes_per_word]
                int_to_check = int.from_bytes(hex_to_check,'little',)
                if widx<((2**(test_config.subbandconfig_ifft[bnk_id][sinkid].ifft_size[sbidx]))//test_config.samples_per_dword):
                    for sidx in range(test_config.samples_per_dword):
                        expected_word_int = expected_word_int + (((sidx+check_count)&0xFFFFFFFFF)<<(sidx*36))
                check_count = check_count + test_config.samples_per_dword
                assert int_to_check==expected_word_int,f"pckidx = {packetidx} sbidx={sbidx} Sinkid={sinkid} Data word {widx} not as expected. Expected={expected_word_int:#x} Received={int_to_check:#x}"
                              
            dut._log.info(f"Receiving a Packet {packetidx} of {test_config.packets_to_check[sinkid]*len(test_config.subbandconfig_ifft[bnk_id][sinkid].stream_num)} from {sinkid} using bankid {bnk_id}")
            packetidx = packetidx + 1
        if idx>20:
          cc_flag=0
        if idx>25:
          link_valid=1
        sample_count = sample_count + input_packet_size
    return packetidx



async def gen_sg_scheduler_data(dut,axis_source,test_config:sg_sched_params):
    sample_count = test_config.init_sample_count # initialize the sample count to a non-zero value, that is a multiple of 16.
    packets_to_sim    = test_config.packets_to_sim
    input_packet_size = test_config.packet_size
    samples_per_dword = test_config.samples_per_dword 
    link_valid = 0
    cc_flag = 1
    for input_packet in range(packets_to_sim):
      dut._log.info(f"Sending Input Packet {input_packet}")
      for widx in range(input_packet_size+1):
          if widx==0:
              header = gen_header_word(  sample_count=sample_count,
                                              samples_per_packet=input_packet_size*16,
                                              link_valid=link_valid,
                                              cc_flag=cc_flag,
                                              fft_scale_schedule=0)
              dut._log.info(f"Sending Header {header:#x} = {header}")
              dword=(header.to_bytes(((samples_per_dword*36)//8),'little'))
          else:
              # Data word
              word_to_send = 0
              for sidx in range(samples_per_dword):
                  word_to_send = word_to_send + (((sample_count&0xFFFFFFFFF)+sidx)<<(sidx*36))
              dword = dword + word_to_send.to_bytes(((samples_per_dword*36)//8),'little') # type: ignore
              sample_count = sample_count + samples_per_dword
      await axis_source.send(dword) # type: ignore
      await axis_source.wait()
      for waitidx in range(24): # 24clocks between packets should create darn near 8GSPS*1.3333 = 10.667GSPS at 700MHz.
          await RisingEdge(dut.dsp_clk)
      # Prep for the next packet to transmit
      if input_packet>20:
          cc_flag=0
      if input_packet>25:
          link_valid=1
    return packets_to_sim

@cocotb.coroutine
async def sg_scheduler_test(dut,test_config:sg_sched_params,idle_inserter=None,backpressure_inserter=None):
    
    packets_to_sim = test_config.packets_to_sim
    samples_per_dword = test_config.samples_per_dword  # sample size of 12bits is assumed in python

    axis_source = AxiStreamSource(bus=AxiStreamBus.from_prefix(dut, prefix="input_message"), clock=dut.dsp_clk, reset=dut.dsp_reset)
    axis_source.log.setLevel(logging.WARN)
    axis_sinkA = AxiStreamSink(bus=AxiStreamBus.from_prefix(entity=dut,prefix="output_messageA"),clock=dut.dsp_clk, reset=dut.dsp_reset)
    axis_sinkB = AxiStreamSink(bus=AxiStreamBus.from_prefix(entity=dut,prefix="output_messageB"),clock=dut.dsp_clk, reset=dut.dsp_reset)
    axis_sinkC = AxiStreamSink(bus=AxiStreamBus.from_prefix(entity=dut,prefix="output_messageC"),clock=dut.dsp_clk, reset=dut.dsp_reset)
    axis_sinkD = AxiStreamSink(bus=AxiStreamBus.from_prefix(entity=dut,prefix="output_messageD"),clock=dut.dsp_clk, reset=dut.dsp_reset)
    axis_sinkA.log.setLevel(logging.WARN)
    axis_sinkB.log.setLevel(logging.WARN)
    axis_sinkC.log.setLevel(logging.WARN)
    axis_sinkD.log.setLevel(logging.WARN)

    axil_master = AxiLiteMaster(AxiLiteBus.from_prefix(entity=dut, prefix="aximm"),
                                dut.aximm_clk,
                                dut.aximm_reset)
    axil_master.write_if.log.setLevel(logging.WARN) # type: ignore
    axil_master.read_if.log.setLevel(logging.WARN) # type: ignore
    if idle_inserter is not None:
        axis_source.set_pause_generator(idle_inserter())
    if backpressure_inserter is not None:
        axis_sinkA.set_pause_generator(backpressure_inserter[0]())
        axis_sinkB.set_pause_generator(backpressure_inserter[1]())
        axis_sinkC.set_pause_generator(backpressure_inserter[2]())
        axis_sinkD.set_pause_generator(backpressure_inserter[3]())

    await reset_dut(resetsig=dut.aximm_reset,clksig=dut.aximm_clk, duration_ns=500)
    dut._log.info(f"Releasing AXI Resets")
    await release_axi_reset(axil_master,dbe_mm.ADDR_DBE_SUBBAND_GENERATOR_DBESUBBANDGENRESETGEN,dut)
    for bankidx in range(len(test_config.subbandconfig_ifft)):
        for ifftidx in range(len(test_config.subbandconfig_ifft[0])):
            await subband_config_write(axil_master=axil_master,
                                    dut=dut,
                                    baseaddr=0,
                                    bankid=bankidx,
                                    ifftprocnum=ifftidx,
                                    config=test_config.subbandconfig_ifft[bankidx][ifftidx])

    for bidx in range(len(test_config.bank_id)):
        await start_scheduler(axil_master=axil_master,
                            dut=dut,
                            baseaddr=0,
                            bankid=test_config.bank_id[bidx],
                            timestamp=test_config.bank_timeswap[bidx])
    await Timer(time=Decimal(value=1000), units="ns")
    sinka_task = cocotb.start_soon(check_sg_sched_data(dut,axis_sinkA,test_config,0))
    sinkb_task = cocotb.start_soon(check_sg_sched_data(dut,axis_sinkB,test_config,1))
    sinkc_task = cocotb.start_soon(check_sg_sched_data(dut,axis_sinkC,test_config,2))
    sinkd_task = cocotb.start_soon(check_sg_sched_data(dut,axis_sinkD,test_config,3))

    # Next we probably want to start sending packets.
    datagen_result=await gen_sg_scheduler_data(dut,axis_source,test_config)
    sinka_result=await with_timeout(trigger=sinka_task,timeout_time=5000,timeout_unit='ns')
    sinkb_result=await with_timeout(trigger=sinka_task,timeout_time=5000,timeout_unit='ns')
    sinkc_result=await with_timeout(trigger=sinka_task,timeout_time=5000,timeout_unit='ns')
    sinkd_result=await with_timeout(trigger=sinka_task,timeout_time=5000,timeout_unit='ns')

    dut._log.info(f"Sent {datagen_result} packets Received {sinka_result},{sinkb_result},{sinkc_result},{sinkd_result} Packets Successfully")       
    raise TestSuccess("Test passed.")

# The default expect errors configures to wait for Lane Lock and also to expect a CRC error on first check
logging.basicConfig(level=logging.WARN)
# to test the parsing at different shifts we shift subband_center by 225
# since 225 mod 16 = 1, that causes all possible 16 shifts to be tested at least once
subband_configifft0 = sg_sched_subband_config(stream_num=[0x0,0x4,0x8,0xc],
                                              ifft_scale_sched=[0xde,0xad,0xbe,0xef],
                                              ifft_size=[9,9,9,9],
                                              postifftgain=[0x8003,0x8002,0x8001,0x8000],
                                              ncofreq=[0x123456789,0x234567890,0x345678901,0x456789012],
                                              ncophase=[0x567890123,0x678901234,0x789012345,0x890123456],
                                              nco_dither=[0x10,0x12,0x13,0x14],
                                              subband_center=[1000,1900,2800,3700],
                                              subband_overlap=[100,101,102,103],
                                              outputgain=[0x9000,0x9001,0x9002,0x9003],
                                              postifftdecimation=[0,1,2,4],
                                              ethquantize=[0,0,0,0])
subband_configifft1 = sg_sched_subband_config(stream_num=[0x1,0x5,0x9,0xd],
                                              ifft_scale_sched=[0xde,0xad,0xbe,0xef],
                                              ifft_size=[9,9,9,9],
                                              postifftgain=[0x8003,0x8002,0x8001,0x8000],
                                              ncofreq=[0x123456789,0x234567890,0x345678901,0x456789012],
                                              ncophase=[0x567890123,0x678901234,0x789012345,0x890123456],
                                              nco_dither=[0x10,0x12,0x13,0x14],
                                              subband_center=[1225,2125,3025,3925],
                                              subband_overlap=[100,101,102,103],
                                              outputgain=[0x9000,0x9001,0x9002,0x9003],
                                              postifftdecimation=[0,1,2,4],
                                              ethquantize=[0,4,2,1])
subband_configifft2 = sg_sched_subband_config(stream_num=[0x2,0x6,0xA,0xe],
                                              ifft_scale_sched=[0xde,0xad,0xbe,0xef],
                                              ifft_size=[9,9,9,9],
                                              postifftgain=[0x8003,0x8002,0x8001,0x8000],
                                              ncofreq=[0x123456789,0x234567890,0x345678901,0x456789012],
                                              ncophase=[0x567890123,0x678901234,0x789012345,0x890123456],
                                              nco_dither=[0x10,0x12,0x13,0x14],
                                              subband_center=[1450,2350,3250,4150],
                                              subband_overlap=[100,101,102,103],
                                              outputgain=[0x9000,0x9001,0x9002,0x9003],
                                              postifftdecimation=[0,1,2,4],
                                              ethquantize=[0,3,2,1])
subband_configifft3 = sg_sched_subband_config(stream_num=[0x3,0x7,0xb,0xf],
                                              ifft_scale_sched=[0xde,0xad,0xbe,0xef],
                                              ifft_size=[9,9,9,9],
                                              postifftgain=[0x8003,0x8002,0x8001,0x8000],
                                              ncofreq=[0x123456789,0x234567890,0x345678901,0x456789012],
                                              ncophase=[0x567890123,0x678901234,0x789012345,0x890123456],
                                              nco_dither=[0x10,0x12,0x13,0x14],
                                              subband_center=[1675,2575,3475,4375],
                                              subband_overlap=[100,101,102,103],
                                              outputgain=[0x9000,0x9001,0x9002,0x9003],
                                              postifftdecimation=[0,1,2,4],
                                              ethquantize=[0,1,2,3])

subband_configifft4 = sg_sched_subband_config(stream_num=[0x10,0x14,0x18,0x1c],
                                              ifft_scale_sched=[0xde,0xad,0xbe,0xef],
                                              ifft_size=[9,9,9,9],
                                              postifftgain=[0x8003,0x8002,0x8001,0x8000],
                                              ncofreq=[0x123456789,0x234567890,0x345678901,0x456789012],
                                              ncophase=[0x567890123,0x678901234,0x789012345,0x890123456],
                                              nco_dither=[0x10,0x12,0x13,0x14],
                                              subband_center=[1000,1900,2800,3700],
                                              subband_overlap=[100,101,102,103],
                                              outputgain=[0x9000,0x9001,0x9002,0x9003],
                                              postifftdecimation=[0,1,2,4],
                                              ethquantize=[5,4,3,2])
subband_configifft5 = sg_sched_subband_config(stream_num=[0x11,0x15,0x19,0x1d],
                                              ifft_scale_sched=[0xde,0xad,0xbe,0xef],
                                              ifft_size=[9,9,9,9],
                                              postifftgain=[0x8003,0x8002,0x8001,0x8000],
                                              ncofreq=[0x123456789,0x234567890,0x345678901,0x456789012],
                                              ncophase=[0x567890123,0x678901234,0x789012345,0x890123456],
                                              nco_dither=[0x10,0x12,0x13,0x14],
                                              subband_center=[1225,2125,3025,3925],
                                              subband_overlap=[100,101,102,103],
                                              outputgain=[0x9000,0x9001,0x9002,0x9003],
                                              postifftdecimation=[0,1,2,4],
                                              ethquantize=[10,11,12,13])
subband_configifft6 = sg_sched_subband_config(stream_num=[0x12,0x16,0x1A,0x1e],
                                              ifft_scale_sched=[0xde,0xad,0xbe,0xef],
                                              ifft_size=[9,9,9,9],
                                              postifftgain=[0x8003,0x8002,0x8001,0x8000],
                                              ncofreq=[0x123456789,0x234567890,0x345678901,0x456789012],
                                              ncophase=[0x567890123,0x678901234,0x789012345,0x890123456],
                                              nco_dither=[0x10,0x12,0x13,0x14],
                                              subband_center=[1450,2350,3250,4150],
                                              subband_overlap=[100,101,102,103],
                                              outputgain=[0x9000,0x9001,0x9002,0x9003],
                                              postifftdecimation=[0,1,2,4],
                                              ethquantize=[0,1,2,3])
subband_configifft7 = sg_sched_subband_config(stream_num=[0x13,0x17,0x1b,0x1f],
                                              ifft_scale_sched=[0xde,0xad,0xbe,0xef],
                                              ifft_size=[9,9,9,9],
                                              postifftgain=[0x8003,0x8002,0x8001,0x8000],
                                              ncofreq=[0x123456789,0x234567890,0x345678901,0x456789012],
                                              ncophase=[0x567890123,0x678901234,0x789012345,0x890123456],
                                              nco_dither=[0x10,0x12,0x13,0x14],
                                              subband_center=[1675,2575,3475,4375],
                                              subband_overlap=[100,101,102,103],
                                              outputgain=[0x9000,0x9001,0x9002,0x9003],
                                              postifftdecimation=[0,1,2,4],
                                              ethquantize=[7,8,9,10])

# For basic config we only test a single bank
subbandconfig_ifft_basic =[[subband_configifft0,subband_configifft1,subband_configifft2,subband_configifft3]]
subbandconfig_ifft_swapping =[[subband_configifft0,subband_configifft1,subband_configifft2,subband_configifft3],[subband_configifft4,subband_configifft5,subband_configifft6,subband_configifft7]]

basic_config = sg_sched_params(512,[512,512,512,512],[524288],[0],subbandconfig_ifft_basic)
basic_config_div2 = sg_sched_params(256,[256,256,256,256],[262144],[0],subbandconfig_ifft_basic) # use this to save sim time
swapping_config = sg_sched_params(512,[512,512,512,512],[524288,524288+50*8192],[0,1],subbandconfig_ifft_swapping)
def cycle_pause_16():
    return itertools.cycle([0,1,1,1,
                            1,1,1,1,
                            1,1,1,1,
                            1,1,1,1])

def cycle_pause_everyother():
    return itertools.cycle([0,1,0,1,
                            0,1,0,1,
                            0,1,0,1,
                            0,1,0,1])

parameterize_test(sg_scheduler_test,"SchedulerNoWait",basic_config,None,None)
parameterize_test(sg_scheduler_test,"SchedulerPauseInput16",basic_config_div2,cycle_pause_16,None)
parameterize_test(sg_scheduler_test,"SchedulerPauseOutput16",basic_config,None,[cycle_pause_16,cycle_pause_16,cycle_pause_16,cycle_pause_16])
parameterize_test(sg_scheduler_test,"SchedulerPauseInputEveryOther",basic_config,cycle_pause_everyother,None)
parameterize_test(sg_scheduler_test,"SchedulerPauseoutputEveryOther",basic_config,None,[cycle_pause_everyother,cycle_pause_everyother,cycle_pause_everyother,cycle_pause_everyother])
parameterize_test(sg_scheduler_test,"SchedulerNoWaitSwapping",swapping_config,None,None)

set_top_level(top_level="dbe_subband_generator_scheduler_cocotb_1_0", top_level_type="entity", top_level_library="siriushdl")


