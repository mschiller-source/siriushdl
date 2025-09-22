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
from sirius_python.sirius_hdl_coco_helpers_1_0 import reset_dut,sg_ovbuff_params
from sirius_python.cocotb_subband_generator_helpers import gen_header_word
import logging
import itertools
async def check_ovbuff_data(axis_sink,test_config:sg_ovbuff_params) -> int:
    bytes_per_word = test_config.samples_per_dword*3
    rx_packet_count = 0
    dcount = test_config.first_packet_sample_num[0]*test_config.samples_per_dword
    dgrpidx =0
    check_count = test_config.first_packet_sample_num[0]*test_config.samples_per_dword
    while rx_packet_count<test_config.packets_to_check:
        
        scale_sched = test_config.fft_scale_sched[dgrpidx]

        if dcount<(test_config.init_sample_count+(21*test_config.input_packet_size*test_config.samples_per_dword)):
            cc_flag=1
        else:
            cc_flag=0
        if dcount>(test_config.init_sample_count+(27*test_config.input_packet_size*test_config.samples_per_dword)):
            link_valid=1
        else:
            link_valid=0
        expected_header_int = gen_header_word( sample_count=dcount,
                                                    samples_per_packet=test_config.packet_size*test_config.samples_per_dword,
                                                    fft_scale_schedule=scale_sched,
                                                    link_valid=link_valid,
                                                    cc_flag=cc_flag,)
        expected_header_bytes = expected_header_int.to_bytes(bytes_per_word,'little')
        frame=await axis_sink.recv()
        #assert len(frame)==(test_config.packet_size+2)*bytes_per_word,f"Expected Packet len={(test_config.packet_size+2)*bytes_per_word} received len={len(frame)}"
        rcved_header = frame.tdata[0:bytes_per_word]
        rcved_header_int = int.from_bytes(rcved_header,'little',signed=False)
        print(f"Packet num {rx_packet_count} dgrpidx={dgrpidx} first_packet_sample_num={test_config.first_packet_sample_num} mulsamples0={test_config.first_packet_sample_num[0]*test_config.samples_per_dword:#x} mulsamples1={test_config.first_packet_sample_num[1]*test_config.samples_per_dword:#x}\n")
        print(f"length frame {len(frame)} length header {len(rcved_header)}\n")
        print(f"ExpectedHeader {expected_header_int:#x}\n      RxHeader {rcved_header_int:#x}")
        print(f"Dcount={dcount:#x} ccthresh={test_config.init_sample_count+(21*test_config.input_packet_size*test_config.samples_per_dword):#x} link_thresh={(test_config.init_sample_count+(26*test_config.input_packet_size*test_config.samples_per_dword)):#x}")

        assert expected_header_int==rcved_header_int,f"Packet {rx_packet_count} Header incorrect.  expected {expected_header_int:#x} received{rcved_header_int:#x}"
        #message_data = frame.tdata[bytes_per_word:]
        # we should check data... But let's skip that for the moment.
        dcount = dcount + test_config.packet_samples_acked*test_config.samples_per_dword
        if len(test_config.fft_scale_sched)>(dgrpidx+1):
            if dcount>=(test_config.first_packet_sample_num[dgrpidx+1]*test_config.samples_per_dword):
                dgrpidx = dgrpidx + 1
        for widx in range(test_config.packet_size+1):
            
            expected_word_int:int = 0
            hex_to_check = frame.tdata[(widx+1)*bytes_per_word:(widx+2)*bytes_per_word]
            int_to_check = int.from_bytes(hex_to_check,'little',)
            if widx<test_config.packet_size: # the footer is always zero but other "data" should be a counting pattern
                for sidx in range(test_config.samples_per_dword):
                    expected_word_int = expected_word_int + (((widx*test_config.samples_per_dword+sidx+check_count)&0xFFFFFF)<<(sidx*24))
            
            assert int_to_check==expected_word_int,f"pckidx = {rx_packet_count} Data word {widx} not as expected. Expected={expected_word_int:#x} Received={int_to_check:#x}"
        assert len(frame)==(test_config.packet_size+2)*bytes_per_word,f"Expected Packet len={(test_config.packet_size+2)*bytes_per_word} received len={len(frame)}"
        check_count = check_count + test_config.packet_samples_acked*test_config.samples_per_dword
        rx_packet_count = rx_packet_count + 1

    return rx_packet_count
    

@cocotb.coroutine
async def sg_ovl_buffer_test(dut,test_config:sg_ovbuff_params,idle_inserter=None,backpressure_inserter=None):
    #dut._log.setLevel(logging.WARN)
    packets_to_sim = test_config.packets_to_sim
    samples_per_dword = test_config.samples_per_dword  # sample size of 12bits is assumed in python
    input_packet_size = test_config.input_packet_size # 320 groups of 16 samples, or 5120 total samples
    axis_source = AxiStreamSource(bus=AxiStreamBus.from_prefix(dut, prefix="input_message"), clock=dut.dsp_clk, reset=dut.dsp_reset)
    axis_source.log.setLevel(logging.WARN)
    axis_sink = AxiStreamSink(bus=AxiStreamBus.from_prefix(entity=dut,prefix="output_message"),clock=dut.dsp625_clk, reset=dut.dsp_reset)
    axis_sink.log.setLevel(logging.WARN)
    if idle_inserter is not None:
        axis_source.set_pause_generator(idle_inserter())
    if backpressure_inserter is not None:
        axis_sink.set_pause_generator(backpressure_inserter())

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
                    word_to_send = word_to_send + (((sample_count&0xFFFFFF)+sidx)<<(sidx*24))
                dword = dword + word_to_send.to_bytes((samples_per_dword*3),'little') # type: ignore
                sample_count = sample_count + samples_per_dword
        await axis_source.send(dword) # type: ignore
        await axis_source.wait()
        if input_packet%3==0:
            await RisingEdge(dut.dsp_clk)
        #for waitidx in range(126): # 126.9973 clocks between packets should create darn near 8GSPS effective input at 700MHz clock, we'll simulate 126 to prove we have margin
        #   await RisingEdge(dut.dsp_clk)
        # Prep for the next packet to transmit
        if input_packet>20:
            cc_flag=0
        if input_packet>25:
            link_valid=1
    packets_processed=await with_timeout(trigger=checkdata_ss,timeout_time=15000,timeout_unit='ns')
    assert packets_processed==test_config.packets_to_check,"Not enough packets received"
    #wait Timer(time=Decimal(value=5000), units="ns")
    dut._log.info(f"Received {packets_processed} Packets Successfully")        
    #raise TestFailure(f"Counter value did not reset to 0.")
    raise TestSuccess("Test passed.")

# The default expect errors configures to wait for Lane Lock and also to expect a CRC error on first check
def cycle_pause_16():
    return itertools.cycle([0,1,1,1,
                            1,1,1,1,
                            1,1,1,1,
                            1,1,1,1])
def cycle_pause_14():
    return itertools.cycle([0,1,1,1,
                            1,1,1,1,
                            1,1,1,1,
                            1,1])
def cycle_pause_24():
    return itertools.cycle([0,1,1,1,
                            1,1,1,1,
                            1,1,1,1,
                            1,1,1,1,
                            1,1,1,1,
                            1,1,1,1])



def cycle_pause_everyother():
    return itertools.cycle([0,1,0,1,
                            0,1,0,1,
                            0,1,0,1,
                            0,1,0,1])

def cycle_pauseduty():
    return itertools.cycle([0,0,0,0,
                            1,1,1,1,
                            1,1,1,1,
                            1,1,1,1])    

basic_config = sg_ovbuff_params(packets_to_sim=512,packets_to_check=175,first_packet_sample_num=[0x90000,0x190000],fft_scale_sched=[0x00DEAD,0x00BEEF],packet_samples_acked=14336,packet_size=16384)
parameterize_test(sg_ovl_buffer_test,"BasicInput_nowait",basic_config,None,None)
parameterize_test(sg_ovl_buffer_test,"BasicInput_wait16",basic_config,cycle_pause_16,None)
# in this block the tready back int to axisource can't be asserted (jesd source)
# Therefore by design the input and output data must be compable rates
# to simulate that we use an equivalent, but different pause cycle on the input when testing tready
parameterize_test(sg_ovl_buffer_test,"BasicInput_tready16",basic_config,cycle_pause_24,cycle_pause_14)
parameterize_test(sg_ovl_buffer_test,"BasicInput_waiteo",basic_config,cycle_pause_everyother,None)
parameterize_test(sg_ovl_buffer_test,"BasicInput_treadyeo",basic_config,cycle_pauseduty,cycle_pause_everyother)

set_top_level(top_level="dbe_subband_generator_overlap_buffer_cocotb_1_0", top_level_type="entity", top_level_library="siriushdl")


