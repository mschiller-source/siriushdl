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
from cocotb.triggers import Timer,RisingEdge,FallingEdge
from cocotbext.axi import AxiStreamBus,AxiStreamSource,AxiStreamSink,AxiStreamFrame
from decimal import Decimal
from sirius_hdl_coco_helpers_1_0 import reset_dut

def gen_header_word(sample_count:int,samples_per_packet:int,link_valid:int,cc_flag:int,fpga_chn:list[int]=[0,1],txcvrid:list[int]=[2,4]):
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

    return header_word


        
@cocotb.coroutine
async def sg_ovl_buffer_test(dut):
    packets_to_sim = 256
    samples_per_dword = 16  # sample size of 12bits is assumed in python
    input_packet_size = 320 # 320 groups of 16 samples, or 5120 total samples
    axis_source = AxiStreamSource(bus=AxiStreamBus.from_prefix(dut, prefix="input_message"), clock=dut.dsp_clk, reset=dut.dsp_reset)
    axis_sink = AxiStreamSink(bus=AxiStreamBus.from_prefix(entity=dut,prefix="output_message"),clock=dut.dsp_clk, reset=dut.dsp_reset)
    cocotb.start_soon(reset_dut(resetsig=dut.dsp_reset,clksig=dut.dsp_clk, duration_ns=500))
    await Timer(time=Decimal(value=1000), units="ns")
    # Block Should be ready
    sample_count = 0x80000 # initialize the sample count to a non-zero value, that is a multiple of 16.
    link_valid = 0
    cc_flag = 1
    await RisingEdge(dut.dsp_clk)
    # Configure the block for two different configurations
    dut.conf_packet_size.value = 8192//samples_per_dword
    dut.conf_packet_samples_acked.value = 6144//samples_per_dword
    dut.conf_first_packet_sample_num.value = 0x90000//samples_per_dword
    dut.conf_last_packet_sample_num.value = 0x100000//samples_per_dword
    dut.conf_new_config.value = 1
    await RisingEdge(dut.dsp_clk)
    dut.conf_new_config.value = 0
    await RisingEdge(dut.dsp_clk)
    await RisingEdge(dut.dsp_clk)
    await RisingEdge(dut.dsp_clk)
    await RisingEdge(dut.dsp_clk)
    dut.conf_packet_size.value = 8192//samples_per_dword
    dut.conf_packet_samples_acked.value = 6144//samples_per_dword
    dut.conf_first_packet_sample_num.value = 0x190000//samples_per_dword
    dut.conf_last_packet_sample_num.value =  0x200000//samples_per_dword
    dut.conf_new_config.value = 1
    await RisingEdge(dut.dsp_clk)
    dut.conf_new_config.value = 0
    await RisingEdge(dut.dsp_clk)


    for input_packet in range(packets_to_sim):
        dut._log.info(f"Sending Packet {input_packet}")
        for widx in range(input_packet_size+1):
            if widx==0:
                header = gen_header_word(sample_count=sample_count,samples_per_packet=input_packet_size*16,link_valid=link_valid,cc_flag=cc_flag)
                dut._log.info(f"Sending Header {header:#x} = {header}")
                dword=(header.to_bytes((samples_per_dword*3),'little'))

            else:
                # Data word
                word_to_send = 0
                for sidx in range(samples_per_dword):
                    word_to_send = word_to_send + (((sample_count&0xFFFFFF)+sidx)<<(sidx*24))
                dword = dword + word_to_send.to_bytes((samples_per_dword*3),'little')
                sample_count = sample_count + 16

        await axis_source.send(dword)
        await axis_source.wait()
        for waitidx in range(70): # 79 clocks between packets should create darn near 8GSPS effective input at 625MHz clock, we'll simulate 70 to prove we have margin
            await RisingEdge(dut.dsp_clk)
        # Prep for the next packet to transmit
        if input_packet>20:
            cc_flag=0
        if input_packet>25:
            link_valid=1        
    #raise TestFailure(f"Counter value did not reset to 0.")
    raise TestSuccess("Test passed.")

# The default expect errors configures to wait for Lane Lock and also to expect a CRC error on first check

parameterize_test(sg_ovl_buffer_test,"BasicInput")
set_top_level(top_level="dbe_subband_generator_overlap_buffer_cocotb_1_0", top_level_type="entity", top_level_library="siriushdl")


