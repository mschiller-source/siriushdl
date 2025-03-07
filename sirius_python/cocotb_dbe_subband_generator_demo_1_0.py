#--------------------------------------------------------------------------------
#--
#-- Unit name:  cocotb_dbe_subband_generator_demo_1_0
#-- Created by: Matthew Schiller
#-- Created on: Feb 13, 2025
#-- Description: CoCoTB Testbench for subband generator Demo Processor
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
#from sirius_hdl_coco_helpers_1_0 import reset_dut,sg_sched_params,release_axi_reset,sirius_helpers.sg_sched_subband_config
import sirius_hdl_coco_helpers_1_0 as sirius_helpers

#from cocotb_subband_generator_helpers import gen_header_word,ifft_filt_write,subband_config_write,start_scheduler,ifft_proc_model
import cocotb_subband_generator_helpers as sg_helpers
import dbe_proto_top_consts as dbe_mm
import logging
import itertools
import numpy as np
from casper_r2sdf_fft import twiddle_gen,pfft,roundsat
from scipy import io
from scipy.fft import fft, ifft,fftshift
import math


@cocotb.coroutine
async def sg_demo_test(dut,test_config:sirius_helpers.sg_demo_params,idle_inserter=None,backpressure_inserter=None):
    axis_source = AxiStreamSource(bus=AxiStreamBus.from_prefix(dut, prefix="input_message"), clock=dut.dsp_clk, reset=dut.dsp_reset)
    axis_source.log.setLevel(logging.WARN)
    axis_sink = AxiStreamSink(bus=AxiStreamBus.from_prefix(entity=dut,prefix="output_message"),clock=dut.dsp_clk, reset=dut.dsp_reset)
    axis_sink.log.setLevel(logging.WARN)
    axil_master = AxiLiteMaster(AxiLiteBus.from_prefix(entity=dut, prefix="aximm"),
                                dut.aximm_clk,
                                dut.aximm_reset)
    if idle_inserter is not None:
        axis_source.set_pause_generator(idle_inserter())
    if backpressure_inserter is not None:
        axis_sink.set_pause_generator(backpressure_inserter[0]())

    await sirius_helpers.reset_dut(resetsig=dut.aximm_reset,clksig=dut.aximm_clk, duration_ns=500)
    dut._log.info(f"Releasing AXI Resets")
    for bankidx in range(len(test_config.sched_params.subbandconfig_ifft)):
        for ifftidx in range(len(test_config.sched_params.subbandconfig_ifft[0])):
            await sg_helpers.subband_config_write(axil_master=axil_master,
                                    dut=dut,
                                    baseaddr=0,
                                    bankid=bankidx,
                                    ifftprocnum=ifftidx,
                                    config=test_config.sched_params.subbandconfig_ifft[bankidx][ifftidx])

    for bidx in range(len(test_config.sched_params.bank_id)):
        await sg_helpers.start_scheduler(axil_master=axil_master,
                            dut=dut,
                            baseaddr=0,
                            bankid=test_config.sched_params.bank_id[bidx],
                            timestamp=test_config.sched_params.bank_timeswap[bidx])
    await Timer(time=Decimal(value=1000), units="ns")

    coef_real = np.array(sg_helpers.coef_real,np.int32)
    coef_imag = np.array(sg_helpers.coef_imag,np.int32)
    
    coef_real = fftshift(coef_real)
    coef_imag = fftshift(coef_imag)
    coef_real = coef_real[3840:4352]
    coef_imag = coef_imag[3840:4352]

    coef_real_unsigned = np.where(coef_real<0,coef_real+(2**18),coef_real)
    coef_imag_unsigned = np.where(coef_imag<0,coef_imag+(2**18),coef_imag)
    coefI = coef_real_unsigned.tolist()
    coefQ = coef_imag_unsigned.tolist()
    await sg_helpers.ifft_filt_write(axil_master,dut,0,0,16,coefI,coefQ)
    await Timer(time=Decimal(value=1000), units="ns")

    for ov_bufidx in range(len(test_config.ovbuff_params.first_packet_sample_num)):
        sg_helpers.start_overlap_buffer(axil_master=axil_master,
                                        dut=dut,baseaddr=0,
                                        FFTSize=test_config.ovbuff_params.packet_size,
                                        FFTPacketSamplesAcked=test_config.ovbuff_params.packet_samples_acked,
                                        FirstPacketStartTime=test_config.ovbuff_params.first_packet_sample_num[ov_bufidx],
                                        FFTScaleSchedule=test_config.ovbuff_params.fft_scale_sched[ov_bufidx],samples_per_word=test_config.ovbuff_params.samples_per_dword)
    
    await Timer(time=Decimal(value=1000), units="ns")
    
    #sinkb_task = cocotb.start_soon(check_sg_sched_data(dut,axis_sinkB,test_config,1))
    #sinkc_task = cocotb.start_soon(check_sg_sched_data(dut,axis_sinkC,test_config,2))
    #sinkd_task = cocotb.start_soon(check_sg_sched_data(dut,axis_sinkD,test_config,3))
    fftsize = test_config.packet_size*test_config.samples_per_dword
    overlap_dec = test_config.subbandconfig_ifft[0][0].subband_overlap[0] // (8192//512)
    d_indices = np.arange(0,test_config.packets_to_sim*(fftsize))
    # Generate a near full scale cw with 12-bits
    data1 = 300*np.exp(1.0j * 2*np.pi * d_indices*(250e6/8e9))
    #data2 = 100*np.exp(1.0j * 2*np.pi * d_indices*(-400e6/8e9))
    noise = np.random.normal(0, 5.5, size=(data1.shape[0]))
    data = data1 + noise
    startcell=0
    fftdata = np.zeros(test_config.packets_to_sim*512,np.complex128)
    for pckidx in range(test_config.packets_to_sim):
        data_to_fft = data[startcell:startcell+fftsize]
        print(f"Creating FFT data for packet {pckidx} data_to_fft.shape = {data_to_fft.shape} startcell={startcell}")
        fftdata[pckidx*fftsize:pckidx*fftsize + fftsize] = fftshift(fft(data_to_fft,fftsize))
        startcell = startcell + overlap_dec
    #print(f"Max real fftdata={np.max(np.abs(np.real(fftdata)))} Max imag fftdata={np.max(np.abs(np.imag(fftdata)))}")
    data_to_send = roundsat(fftdata/8,1,17,0,1,1,1)
    #print(f"Max real data_to_send={np.max(np.abs(np.real(data_to_send)))} Max imag data_to_send={np.max(np.abs(np.imag(data_to_send)))}")
    sink_task = cocotb.start_soon(sirius_helpers.check_ifft_proc_out(dut,axis_sink,test_config,coef_real,coef_imag,data_to_send))


    matdict = {}
    matdict['data'] = data_to_send
    matdict['float_data'] = fftdata
    io.savemat('ifft_testin.mat', matdict)

    # Next we probably want to start sending packets.
    datagen_result=await sirius_helpers.gen_ifft_proc_in(dut,axis_source,test_config,data_to_send)
    sink_result=await with_timeout(trigger=sink_task,timeout_time=5000,timeout_unit='ns')
    #sinkb_result=await with_timeout(trigger=sinka_task,timeout_time=5000,timeout_unit='ns')
    #sinkc_result=await with_timeout(trigger=sinka_task,timeout_time=5000,timeout_unit='ns')
    #sinkd_result=await with_timeout(trigger=sinka_task,timeout_time=5000,timeout_unit='ns')

    dut._log.info(f"Sent {datagen_result} packets Received {sink_result} Packets Successfully")       
    raise TestSuccess("Test passed.")

# The default expect errors configures to wait for Lane Lock and also to expect a CRC error on first check
logging.basicConfig(level=logging.WARN)
# to test the parsing at different shifts we shift subband_center by 225
# since 225 mod 16 = 1, that causes all possible 16 shifts to be tested at least once
subband_configifft0 = sirius_helpers.sg_sched_subband_config(stream_num=[0x0,0x4,0x8,0xc],
                                              ifft_scale_sched=[0xde,0xad,0xbe,0xef],
                                              ifft_size=[9,9,9,9],
                                              postifftgain=[65536,32768,16384,8192],
                                              ncofreq=[0x123456789,0x234567890,0x345678901,0x456789012],
                                              ncophase=[0x567890123,0x678901234,0x789012345,0x890123456],
                                              nco_dither=[0x10,0x12,0x13,0x14],
                                              subband_center=[1000,1900,2800,3700],
                                              subband_overlap=[7168,7168,7168,7168],
                                              outputgain=[65536,32768,16384,8192],
                                              postifftdecimation=[1,1,1,1],
                                              ethquantize=[0,1,2,3])
subband_configifft1 = sirius_helpers.sg_sched_subband_config(stream_num=[0x1,0x5,0x9,0xd],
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
                                              ethquantize=[4,5,6,7])
subband_configifft2 = sirius_helpers.sg_sched_subband_config(stream_num=[0x2,0x6,0xA,0xe],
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
                                              ethquantize=[8,9,10,11])
subband_configifft3 = sirius_helpers.sg_sched_subband_config(stream_num=[0x3,0x7,0xb,0xf],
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
                                              ethquantize=[12,13,14,15])

subband_configifft4 = sirius_helpers.sg_sched_subband_config(stream_num=[0x10,0x14,0x18,0x1c],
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
                                              ethquantize=[0,1,2,3])
subband_configifft5 = sirius_helpers.sg_sched_subband_config(stream_num=[0x11,0x15,0x19,0x1d],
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
                                              ethquantize=[6,5,4,3])
subband_configifft6 = sirius_helpers.sg_sched_subband_config(stream_num=[0x12,0x16,0x1A,0x1e],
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
                                              ethquantize=[5,4,3,2])
subband_configifft7 = sirius_helpers.sg_sched_subband_config(stream_num=[0x13,0x17,0x1b,0x1f],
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
                                              ethquantize=[1,2,3,4])

# For basic config we only test a single bank
subbandconfig_ifft_basic =[[subband_configifft0,subband_configifft1,subband_configifft2,subband_configifft3]]
subbandconfig_ifft_swapping =[[subband_configifft0,subband_configifft1,subband_configifft2,subband_configifft3],[subband_configifft4,subband_configifft5,subband_configifft6,subband_configifft7]]

basic_config = sirius_helpers.sg_sched_params(512,[512-4],[524288],[0],subbandconfig_ifft_basic,16,512)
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

parameterize_test(sg_scheduler_test,"IfftProcNoWait",basic_config,None,None)
#parameterize_test(sg_scheduler_test,"SchedulerPauseInput16",basic_config_div2,cycle_pause_16,None)
#parameterize_test(sg_scheduler_test,"SchedulerPauseOutput16",basic_config,None,[cycle_pause_16,cycle_pause_16,cycle_pause_16,cycle_pause_16])
#parameterize_test(sg_scheduler_test,"SchedulerPauseInputEveryOther",basic_config,cycle_pause_everyother,None)
#parameterize_test(sg_scheduler_test,"SchedulerPauseoutputEveryOther",basic_config,None,[cycle_pause_everyother,cycle_pause_everyother,cycle_pause_everyother,cycle_pause_everyother])
#parameterize_test(sg_scheduler_test,"SchedulerNoWaitSwapping",swapping_config,None,None)

set_top_level(top_level="dbe_subband_generator_demo_cocotb_1_0", top_level_type="entity", top_level_library="siriushdl")


