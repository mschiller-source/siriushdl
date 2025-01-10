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
from sirius_hdl_coco_helpers_1_0 import reset_dut,sg_sched_params,release_axi_reset
from cocotb_subband_generator_helpers import gen_header_word,subband_config_write,start_scheduler
import dbe_proto_top_consts as dbe_mm
import logging

async def check_sg_sched_data(dut,axis_sink,test_config:sg_sched_params,sinkid:int):
    idx:int = 0
    for idx in range(test_config.packets_to_check[sinkid]):
        frame=await axis_sink.recv()
        dut._log.info(f"Receiving a Packet {idx} of {test_config.packets_to_check[sinkid]} from {sinkid} Not checking contents!!!")
    return idx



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
              dword=(header.to_bytes((samples_per_dword*3),'little'))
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
async def sg_scheduler_test(dut,test_config:sg_sched_params):
    
    packets_to_sim = test_config.packets_to_sim
    samples_per_dword = test_config.samples_per_dword  # sample size of 12bits is assumed in python

    axis_source = AxiStreamSource(bus=AxiStreamBus.from_prefix(dut, prefix="input_message"), clock=dut.dsp_clk, reset=dut.dsp_reset)
    axis_sinkA = AxiStreamSink(bus=AxiStreamBus.from_prefix(entity=dut,prefix="output_messageA"),clock=dut.dsp_clk, reset=dut.dsp_reset)
    axis_sinkB = AxiStreamSink(bus=AxiStreamBus.from_prefix(entity=dut,prefix="output_messageB"),clock=dut.dsp_clk, reset=dut.dsp_reset)
    axis_sinkC = AxiStreamSink(bus=AxiStreamBus.from_prefix(entity=dut,prefix="output_messageC"),clock=dut.dsp_clk, reset=dut.dsp_reset)
    axis_sinkD = AxiStreamSink(bus=AxiStreamBus.from_prefix(entity=dut,prefix="output_messageD"),clock=dut.dsp_clk, reset=dut.dsp_reset)
    axil_master = AxiLiteMaster(AxiLiteBus.from_prefix(entity=dut, prefix="aximm"),
                                dut.aximm_clk,
                                dut.aximm_reset)
    await reset_dut(resetsig=dut.aximm_reset,clksig=dut.aximm_clk, duration_ns=500)
    dut._log.info(f"Releasing AXI Resets")
    await release_axi_reset(axil_master,dbe_mm.ADDR_DBE_SUBBAND_GENERATOR_DBESUBBANDGENRESETGEN,dut)
 
    await subband_config_write(axil_master=axil_master,
                               dut=dut,
                               baseaddr=0,
                               bankid=0,
                               ifftprocnum=0,
                               stream_num=[0,1,2],
                               ifft_scale_sched=[0xde,0xad,0xbe],
                               ifft_size=[9,9,9],
                               postifftgain=[0x8002,0x8001,0x8000],
                               ncofreq=[0x123456789,0x234567890,0x345678901],
                               ncophase=[0x456789012,0x567890123,0x678901234],
                               nco_dither=[0x10,0x12,0x14],
                               subband_center=[1000,1896,2792],
                               subband_overlap=[100,101,102],
                               outputgain=[0x9000,0x9001,0x9002],
                               postifftdecimations=[0,1,2])

    await subband_config_write(axil_master=axil_master,
                               dut=dut,
                               baseaddr=0,
                               bankid=0,
                               ifftprocnum=1,
                               stream_num=[0,1,2],
                               ifft_scale_sched=[0xde,0xad,0xbe],
                               ifft_size=[9,9,9],
                               postifftgain=[0x8005,0x8004,0x8003],
                               ncofreq=[0x123456789,0x234567890,0x345678901],
                               ncophase=[0x456789012,0x567890123,0x678901234],
                               nco_dither=[0x10,0x12,0x14],
                               subband_center=[1224,2120,3016],
                               subband_overlap=[100,101,102],
                               outputgain=[0x9000,0x9001,0x9002],
                               postifftdecimations=[0,1,2])
    await subband_config_write(axil_master=axil_master,
                               dut=dut,
                               baseaddr=0,
                               bankid=0,
                               ifftprocnum=2,
                               stream_num=[0,1,2],
                               ifft_scale_sched=[0xde,0xad,0xbe],
                               ifft_size=[9,9,9],
                               postifftgain=[0x8008,0x8007,0x8006],
                               ncofreq=[0x123456789,0x234567890,0x345678901],
                               ncophase=[0x456789012,0x567890123,0x678901234],
                               nco_dither=[0x10,0x12,0x14],
                               subband_center=[1448,2344,3240],
                               subband_overlap=[100,101,102],
                               outputgain=[0x9000,0x9001,0x9002],
                               postifftdecimations=[0,1,2])
    await subband_config_write(axil_master=axil_master,
                               dut=dut,
                               baseaddr=0,
                               bankid=0,
                               ifftprocnum=3,
                               stream_num=[0,1,2],
                               ifft_scale_sched=[0xde,0xad,0xbe],
                               ifft_size=[9,9,9],
                               postifftgain=[0x800B,0x800A,0x8009],
                               ncofreq=[0x123456789,0x234567890,0x345678901],
                               ncophase=[0x456789012,0x567890123,0x678901234],
                               nco_dither=[0x10,0x12,0x14],
                               subband_center=[1672,2568,3464],
                               subband_overlap=[100,101,102],
                               outputgain=[0x9000,0x9001,0x9002],
                               postifftdecimations=[0,1,2])    
    await start_scheduler(axil_master=axil_master,
                          dut=dut,
                          baseaddr=0,
                          bankid=0,
                          timestamp=test_config.init_sample_count)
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
basic_config = sg_sched_params(512,[512,512,512,512])
parameterize_test(sg_scheduler_test,"BasicInput",basic_config)
set_top_level(top_level="dbe_subband_generator_scheduler_cocotb_1_0", top_level_type="entity", top_level_library="siriushdl")


