#--------------------------------------------------------------------------------
#--
#-- Unit name:  cocotb_dbe_subband_generator_overlap_buffer_1_0
#-- Created by: Matthew Schiller
#-- Created on: Jan 2, 2025
#-- Description: CoCoTB Testbench for sbg_overlap_buffer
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
from cocotbext.axi import AxiStreamBus,AxiStreamSource,AxiStreamSink,AxiStreamFrame
from decimal import Decimal
from sirius_hdl_coco_helpers_1_0 import reset_dut,sg_ovbuff_params
import copy



def gen_header_word(sample_count:int,samples_per_packet:int,link_valid:int,cc_flag:int,scale_schedule:int,fpga_chn:list[int]=[0,1],txcvrid:list[int]=[2,4]):
    #header word!  Generate a header
    header_word = 0xdeadbeef # set the 32-bit stream number to something fun
    header_word = header_word + ((0x12345678)<<32) # set the EPOCH to something fun as well
    header_word = header_word + ((sample_count&0xFFFFFFFFFFFFFFFF)<<64)
    header_word = header_word + ((fpga_chn[0]&0xFF)<<128)
    header_word = header_word + ((txcvrid[0]&0xFF)<<136)
    header_word = header_word + ((fpga_chn[1]&0xFF)<<144)
    header_word = header_word + ((txcvrid[1]&0xFF)<<152)
    header_word = header_word + ((samples_per_packet&0x3FFFFFFF)<<160)
    header_word = header_word + ((link_valid&0x1)<<190)
    header_word = header_word + ((cc_flag&0x1)<<191)
    #print(f"Header word before scalesched: {header_word} = {header_word:#x}")
    header_word = header_word + (scale_schedule<<192)
    #print(f"Header word After scalesched: {header_word} = {header_word:#x} scale_sched={scale_schedule:#x}")
    return header_word

async def check_ovbuff_data(axis_sink,test_config:sg_ovbuff_params) -> int:
    bytes_per_word = test_config.samples_per_dword*3
    rx_packet_count = 0
    dcount = test_config.first_packet_sample_num[0]*test_config.samples_per_dword
    dgrpidx =0
    while rx_packet_count<test_config.packets_to_check:
        
        scale_sched = test_config.fft_scale_sched[dgrpidx]

        if dcount<(test_config.init_sample_count+(21*test_config.input_packet_size*test_config.samples_per_dword)):
            cc_flag=1
        else:
            cc_flag=0
        if dcount>(test_config.init_sample_count+(26*test_config.input_packet_size*test_config.samples_per_dword)):
            link_valid=1
        else:
            link_valid=0
        expected_header_int = gen_header_word(sample_count=dcount,samples_per_packet=test_config.packet_size*test_config.samples_per_dword,scale_schedule=scale_sched,link_valid=link_valid,cc_flag=cc_flag,)
        expected_header_bytes = expected_header_int.to_bytes(bytes_per_word,'little')
        frame=await axis_sink.recv()
        rcved_header = frame.tdata[0:bytes_per_word]
        rcved_header_int = int.from_bytes(rcved_header,'little',signed=False)
        print(f"Packet num {rx_packet_count} dgrpidx={dgrpidx} first_packet_sample_num={test_config.first_packet_sample_num}\n")
        print(f"length frame {len(frame)} length header {len(rcved_header)}\n")
        print(f"ExpectedHeader {expected_header_int:#x}\n      RxHeader {rcved_header_int:#x}")
        print(f"Dcount={dcount:#x} ccthresh={test_config.init_sample_count+(21*test_config.input_packet_size*test_config.samples_per_dword):#x} link_thresh={(test_config.init_sample_count+(26*test_config.input_packet_size*test_config.samples_per_dword)):#x}")

        assert expected_header_int==rcved_header_int,f"Packet {rx_packet_count} Header incorrect.  expected {expected_header_int:#x} received{rcved_header_int:#x}"
        message_data = frame.tdata[bytes_per_word:]
        # we should check data... But let's skip that for the moment.
        dcount = dcount + test_config.packet_samples_acked*test_config.samples_per_dword
        if len(test_config.fft_scale_sched)>(dgrpidx+1):
            if dcount>=(test_config.first_packet_sample_num[dgrpidx+1]*test_config.samples_per_dword):
                dgrpidx = dgrpidx + 1
        rx_packet_count = rx_packet_count + 1
    return rx_packet_count
    

@cocotb.coroutine
async def sg_ovl_buffer_test(dut,test_config:sg_ovbuff_params):
    packets_to_sim = test_config.packets_to_sim
    samples_per_dword = test_config.samples_per_dword  # sample size of 12bits is assumed in python
    input_packet_size = test_config.input_packet_size # 320 groups of 16 samples, or 5120 total samples
    axis_source = AxiStreamSource(bus=AxiStreamBus.from_prefix(dut, prefix="input_message"), clock=dut.dsp_clk, reset=dut.dsp_reset)
    axis_sink = AxiStreamSink(bus=AxiStreamBus.from_prefix(entity=dut,prefix="output_message"),clock=dut.dsp_clk, reset=dut.dsp_reset)
    cocotb.start_soon(reset_dut(resetsig=dut.dsp_reset,clksig=dut.dsp_clk, duration_ns=500))
    checkdata_ss = cocotb.start_soon(coro=check_ovbuff_data(axis_sink,test_config))
    await Timer(time=Decimal(value=1000), units="ns")
    # Block Should be ready
    sample_count = test_config.init_sample_count # initialize the sample count to a non-zero value, that is a multiple of 16.
    link_valid = 0
    cc_flag = 1
    for confidx in range(len(test_config.first_packet_sample_num)):
        await RisingEdge(dut.aximm_clk)
        # Configure the block for two different configurations
        dut.conf_packet_size.value = test_config.packet_size
        dut.conf_packet_samples_acked.value = test_config.packet_samples_acked
        dut.conf_first_packet_sample_num.value = test_config.first_packet_sample_num[confidx]
        dut.conf_fft_scale_sched.value = test_config.fft_scale_sched[confidx]
        dut.conf_new_config.value = 1
        await RisingEdge(dut.aximm_clk)
        dut.conf_new_config.value = 0
        await RisingEdge(dut.aximm_clk)
        await RisingEdge(dut.aximm_clk)
        await RisingEdge(dut.dsp_clk)
        await RisingEdge(dut.dsp_clk)



    for input_packet in range(packets_to_sim):
        dut._log.info(f"Sending Packet {input_packet}")
        for widx in range(input_packet_size+1):
            if widx==0:
                header = gen_header_word(sample_count=sample_count,samples_per_packet=input_packet_size*16,link_valid=link_valid,cc_flag=cc_flag,scale_schedule=0)
                dut._log.info(f"Sending Header {header:#x} = {header}")
                dword=(header.to_bytes((samples_per_dword*3),'little'))

            else:
                # Data word
                word_to_send = 0
                for sidx in range(samples_per_dword):
                    word_to_send = word_to_send + (((sample_count&0xFFFFFF)+sidx)<<(sidx*24))
                dword = dword + word_to_send.to_bytes((samples_per_dword*3),'little') # type: ignore
                sample_count = sample_count + 16
        await axis_source.send(dword) # type: ignore
        await axis_source.wait()
        for waitidx in range(126): # 126.9973 clocks between packets should create darn near 8GSPS effective input at 700MHz clock, we'll simulate 126 to prove we have margin
            await RisingEdge(dut.dsp_clk)
        # Prep for the next packet to transmit
        if input_packet>20:
            cc_flag=0
        if input_packet>25:
            link_valid=1
    packets_processed=await with_timeout(trigger=checkdata_ss,timeout_time=5000,timeout_unit='ns')
    assert packets_processed==test_config.packets_to_check,"Not enough packets received"
    #wait Timer(time=Decimal(value=5000), units="ns")
    dut._log.info(f"Received {packets_processed} Packets Successfully")        
    #raise TestFailure(f"Counter value did not reset to 0.")
    raise TestSuccess("Test passed.")

# The default expect errors configures to wait for Lane Lock and also to expect a CRC error on first check
basic_config = sg_ovbuff_params(512,400,[0x90000,0x190000],[0x00DEAD,0x00BEEF])
parameterize_test(sg_ovl_buffer_test,"BasicInput",basic_config)
set_top_level(top_level="dbe_subband_generator_overlap_buffer_cocotb_1_0", top_level_type="entity", top_level_library="siriushdl")


