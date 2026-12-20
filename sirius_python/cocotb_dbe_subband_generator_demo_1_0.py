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
import os
import typing
import cocotb
from vcst.utils import set_top_level # pyright: ignore[reportMissingImports]
from sirius_python.sirius_hdl_coco_helpers_1_0 import parameterize_test
from cocotb.triggers import Timer,RisingEdge,FallingEdge,with_timeout # pyright: ignore[reportMissingImports]
from cocotbext.axi import AxiStreamBus,AxiLiteBus,AxiStreamSource,AxiStreamSink,AxiLiteMaster,AxiStreamFrame # pyright: ignore[reportMissingImports]
from decimal import Decimal
#from sirius_hdl_coco_helpers_1_0 import reset_dut,sg_sched_params,release_axi_reset,sirius_helpers.sg_sched_subband_config
import sirius_python.sirius_hdl_coco_helpers_1_0 as sirius_helpers

#from cocotb_subband_generator_helpers import gen_header_word,ifft_filt_write,subband_config_write,start_scheduler,ifft_proc_model
import sirius_python.cocotb_subband_generator_helpers as sg_helpers
from sirius_python.sirius_mmap import dbe_proto_top_consts as dbe_mm
import logging
import itertools
import numpy as np
#from casper_r2sdf_fft import twiddle_gen,pfft,roundsat
from sirius_python.math_fft_engine_1_0 import twiddle_gen,pfft
from sirius_python.math_round_sat_1_0 import roundsat
from scipy import io
from scipy.fft import fft, ifft,fftshift
import math
from sirius_python.dbe_subband_generator_nco_model_1_0 import DbeSubbandGeneratorNco

async def tb_load_roms(dut, nco):
  hdlFullCosineLut = np.zeros(2**(nco.lutTableDepthLog+2), dtype=np.int32)
  hdlFullSineLut = np.zeros(2**(nco.lutTableDepthLog+2), dtype=np.int32)
  for addr in range(2**(nco.lutTableDepthLog+2)):
    dut.i_phase_addr.value = addr
    await Timer(1, unit="ns")
    hdlFullCosineLut[addr] = nco.to_signed_int(int(dut.o_cosine_rom.value), nco.bitsPerIQ)
    hdlFullSineLut[addr] = nco.to_signed_int(int(dut.o_sine_rom.value), nco.bitsPerIQ)

  nco.hdlFullCosineLut = hdlFullCosineLut 
  nco.hdlFullSineLut = hdlFullSineLut 

async def check_errors(dut,aximm,tests):
    for idx in range(tests):
        print(f"Checking AXI Errors")
        buff_error= await sirius_helpers.read_axi_int(aximm,dbe_mm.ADDR_DBE_SUBBAND_GENERATOR_OVERLAPBUFFERERRORS)
        await Timer(time=Decimal(value=100), unit="ns")
        assert buff_error==0,f"Buff Error Detected 0x{buff_error:#x}"
        fft_ovfl = await sirius_helpers.read_axi_int(aximm,dbe_mm.ADDR_DBE_SUBBAND_GENERATOR_FFT_OVERFLOW)
        await Timer(time=Decimal(value=100), unit="ns")
        assert fft_ovfl==0,f"FFT Overflow Detected 0x{fft_ovfl:#x}"
        ffterr = await sirius_helpers.read_axi_int(aximm,dbe_mm.ADDR_DBE_SUBBAND_GENERATOR_FFT_ERRORS)
        await Timer(time=Decimal(value=100), unit="ns")
        assert ffterr==0,f"FFT Error Detected 0x{ffterr:#x}"
        scherr = await sirius_helpers.read_axi_int(aximm,dbe_mm.ADDR_DBE_SUBBAND_GENERATOR_IFFTPROC0ERRORREG)
        await Timer(time=Decimal(value=100), unit="ns")
        assert scherr==0,f"Scheduler Error detected 0x{scherr:#x}"
        for procidx in range(4):
            baseaddr = dbe_mm.ADDR_DBE_SUBBAND_GENERATOR_IFFTPROC0ERRORREG+procidx*12
            procerr = await sirius_helpers.read_axi_int(aximm,baseaddr)
            await Timer(time=Decimal(value=100), unit="ns")
            assert procerr==0,f"IFFT Proc {procidx} error detected 0x{procerr:#x}"
            procffterr = await sirius_helpers.read_axi_int(aximm,baseaddr+4)
            await Timer(time=Decimal(value=100), unit="ns")
            assert procerr==0,f"IFFT Proc {procidx} iffterror detected 0x{procffterr:#x}"
            procfftovf = await sirius_helpers.read_axi_int(aximm,baseaddr+8)
            await Timer(time=Decimal(value=100), unit="ns")
            assert procfftovf==0,f"IFFT Proc {procidx} ifftovfl detected 0x{procfftovf:#x}"
        #await Timer(time=Decimal(value=1000), unit="ns")
    return 0


async def process_gen_packet(dut,axis_sink,test_config:sirius_helpers.sg_demo_params,data_transmitted,filename, out_samples, channels,dout_width=18,trust_headers=False):
    bytes_per_word = (test_config.sched_params.samples_per_dword * (dout_width*2))//8
    #out_samples=test_config.sched_params.subbandconfig_ifft[0][0].subband_overlap[0]//(8192//512)
    #dout_width = 18
    samp_mask = (2**dout_width)-1
    #if test_config.sched_params.subbandconfig_ifft[0][0].postifftdecimation[0]==1:
    #    out_samples=out_samples//2
    #elif test_config.sched_params.subbandconfig_ifft[0][0].postifftdecimation[0]==3:
    #    out_samples=out_samples//4
    chidx = channels-1
    vhdl_cdata = np.zeros([channels,test_config.sched_params.packets_to_check[0]*out_samples],np.complex128)
        #channels = 16
    msgidx = [0,0,0,0,
              0,0,0,0,
              0,0,0,0,
              0,0,0,0]
    print(f"Waiting for packets for {filename} with dout_width={dout_width} channel={channels} out_samples={out_samples} bytes_per_word={bytes_per_word} samp_mask={samp_mask:#x}")
    matdict = {}
    for idx in range(channels*test_config.sched_params.packets_to_check[0]):
        frame=await axis_sink.recv()
        print(f"Receiving Packet {idx} of {channels*test_config.sched_params.packets_to_check[0]} {filename}")
        #print(f"msgidx {msgidx} {filename}")
        message = frame.tdata
        rcved_header = message[0:bytes_per_word]
        rcved_header_int = int.from_bytes(rcved_header,'little',signed=False)
        if channels==16:
            # for 16 trust headers
            chidx = rcved_header_int&15
        else:
            #for everything else just iterate....
            if chidx==(channels-1):
                chidx=0
            else:
                chidx=chidx+1

        #print(f"Chidx {chidx} Header = {rcved_header_int:#x} {rcved_header_int} {filename}")
        for widx in range(out_samples//test_config.sched_params.samples_per_dword):
            expected_word_int:int = 0
            # skip the header word in our indexing.
            hex_to_check = message[(widx+1)*bytes_per_word:(widx+2)*bytes_per_word]
            int_to_check = int.from_bytes(hex_to_check,'little',)
            # now we need to convert to dout_width samples and store it as a variable
            for sidx in range(test_config.sched_params.samples_per_dword):
                vhdli = (int_to_check>>((sidx*(dout_width*2))+dout_width))&(samp_mask)
                vhdlq = (int_to_check>>((sidx*(dout_width*2))))&(samp_mask)
                # convert back to signed integers
                if vhdli>=(2**(dout_width-1)):
                    vhdli = vhdli - (2**dout_width)
                if vhdlq>=(2**(dout_width-1)):
                    vhdlq = vhdlq - (2**dout_width)
                vhdl_cdata[chidx,msgidx[chidx]+sidx+widx*test_config.sched_params.samples_per_dword]=vhdli + 1j*vhdlq
               
        matdict = {}
        matdict['vhdl_cdata'] = vhdl_cdata
        matdict['data_transmit'] = data_transmitted
        #matdict['header_data'] = rcved_header
        #if idx%256==16: 
        print(f"Saving {filename} at idx={idx}")
        io.savemat(sirius_helpers.output_file_path(filename), matdict)
        msgidx[chidx] = msgidx[chidx] + out_samples
    print(f"Saving {filename} at sim end")
    io.savemat(sirius_helpers.output_file_path(filename), matdict)


async def check_odata(dut,axis_sink,test_config:sirius_helpers.sg_demo_params,data_transmitted,filename, out_samples,nco,channels=16,dout_width=18,trust_headers=True):
    sg_modelobj = sg_helpers.sg_model(data_transmitted,test_config)
    #modeldata,expected_header_int = sg_modelobj.get_subband_data(0)
    #modeldata = np.squeeze(modeldata)
    bytes_per_word = (test_config.sched_params.samples_per_dword * (dout_width*2))//8
    #out_samples=test_config.sched_params.subbandconfig_ifft[0][0].subband_overlap[0]//(8192//512)
    #dout_width = 18
    samp_mask = (2**dout_width)-1
    #if test_config.sched_params.subbandconfig_ifft[0][0].postifftdecimation[0]==1:
    #    out_samples=out_samples//2
    #elif test_config.sched_params.subbandconfig_ifft[0][0].postifftdecimation[0]==3:
    #    out_samples=out_samples//4
    chidx = channels-1
    vhdl_cdata = np.zeros([channels,test_config.sched_params.packets_to_check[0]*out_samples],np.complex128)
    py_cdata = np.zeros([channels,test_config.sched_params.packets_to_check[0]*out_samples],np.complex128)
        #channels = 16
    msgidx = [0,0,0,0,
              0,0,0,0,
              0,0,0,0,
              0,0,0,0]
    print(f"Waiting for packets for {filename} with dout_width={dout_width} channel={channels} out_samples={out_samples} bytes_per_word={bytes_per_word} samp_mask={samp_mask:#x}")
    matdict = {}
    matdict['data_transmit'] = data_transmitted
    for idx in range(channels*test_config.sched_params.packets_to_check[0]):
        #if idx%channels==0:
        #    fft_dict = {}
        #    fft_dict['fft_cdata'] = sg_modelobj.cur_fft_data
        #    print(f"Saving fft{idx}.mat at idx={idx}")
        #    io.savemat(f"fft{idx}.mat", fft_dict)  
        frame=await axis_sink.recv()
        print(f"Receiving Packet {idx} of {channels*test_config.sched_params.packets_to_check[0]} {filename}")
        print(f"msgidx {msgidx} {filename}")
        message = frame.tdata
        rcved_header = message[0:bytes_per_word]
        rcved_header_int = int.from_bytes(rcved_header,'little',signed=False)
        if trust_headers:
            # for 16 trust headers
            chidx = rcved_header_int&15
        else:
            #for everything else just iterate....
            if chidx==(channels-1):
                chidx=0
            else:
                chidx=chidx+1
        modeldata,expected_header_int = sg_modelobj.get_subband_data(chidx,nco)
        modeldata = np.squeeze(modeldata)
        expected_header_bytes = expected_header_int.to_bytes(bytes_per_word,'little')
        assert rcved_header==expected_header_bytes,f"pckidx = {idx} chidx={chidx} Header not expected\n received {rcved_header_int:#x}\n expected {expected_header_int:#x}"
        print(f"Chidx {chidx} Header = {rcved_header_int:#x} {rcved_header_int} {filename}")
        vhdl_check_data = np.zeros([1,out_samples],np.complex128)
        print(f"modeldata.shape = {modeldata.shape} out_samples={out_samples} spdword={test_config.sched_params.samples_per_dword}")
        for widx in range(out_samples//test_config.sched_params.samples_per_dword):
            expected_word_int:int = 0
            # skip the header word in our indexing.
            hex_to_check = message[(widx+1)*bytes_per_word:(widx+2)*bytes_per_word]
            int_to_check = int.from_bytes(hex_to_check,'little',)
            # now we need to convert to dout_width samples and store it as a variable
            for sidx in range(test_config.sched_params.samples_per_dword):
                vhdli = (int_to_check>>((sidx*(dout_width*2))+dout_width))&(samp_mask)
                vhdlq = (int_to_check>>((sidx*(dout_width*2))))&(samp_mask)
                # convert back to signed integers
                if vhdli>=(2**(dout_width-1)):
                    vhdli = vhdli - (2**dout_width)
                if vhdlq>=(2**(dout_width-1)):
                    vhdlq = vhdlq - (2**dout_width)
                #if widx==0:
                #    if sidx==0:
                #        print(f"int_to_check={int_to_check:#x} vhdli={vhdli} vhdlq={vhdlq} dout_width={dout_width} samp_mask={samp_mask}")
                #        if np.abs(vhdli + 1j*vhdlq)>0:
                #            print(f"Non Zero Data on ch {chidx} for {filename}")
                #vhdl_cdata[chidx,msgidx[chidx]+sidx+widx*test_config.sched_params.samples_per_dword]=vhdli + 1j*vhdlq
                expectedI = int(np.real(modeldata[sidx+widx*test_config.sched_params.samples_per_dword]))
                expectedQ = int(np.imag(modeldata[sidx+widx*test_config.sched_params.samples_per_dword]))
                assert vhdli==expectedI,f"pckidx = {idx} chidx={chidx} sidx={sidx}  I Data word not as expected. Expected={int(expectedI):#x} Received={vhdli:#x}"
                assert vhdlq==expectedQ,f"pckidx = {idx} chidx={chidx} sidx={sidx}  Q Data word not as expected. Expected={int(expectedQ):#x} Received={vhdlq:#x}"
                vhdl_check_data[0,sidx+widx*test_config.sched_params.samples_per_dword] = vhdli + 1j*vhdlq
        
        vhdl_cdata[chidx,msgidx[chidx]:msgidx[chidx]+out_samples] = vhdl_check_data
        py_cdata[chidx,msgidx[chidx]:msgidx[chidx]+out_samples] = modeldata
        matdict = {}
        matdict['vhdl_cdata'] = vhdl_cdata
        matdict['py_cdata'] = py_cdata
        matdict['data_transmit'] = data_transmitted
        #matdict['header_data'] = rcved_header
        if idx%256==16: 
            print(f"Saving {filename} at idx={idx}")
            io.savemat(sirius_helpers.output_file_path(filename), matdict)
        if idx%channels==(channels-1):
            sg_modelobj.get_next_fft()
          

        msgidx[chidx] = msgidx[chidx] + out_samples

    print(f"Saving {filename} at sim end")
    io.savemat(sirius_helpers.output_file_path(filename), matdict)




async def sg_demo_test(dut,test_config8192:sirius_helpers.sg_demo_params,test_config16k:sirius_helpers.sg_demo_params,data_to_transmit8192,data_to_transmit16k,nco,idle_inserter=None,backpressure_inserter=None):
    await sirius_helpers.reset_dut(resetsig=dut.aximm_reset,clksig=dut.aximm_clk, duration_ns=500)
    dut._log.info(f"Releasing AXI Resets")
    await Timer(time=Decimal(value=100), unit="ns")
    if dut.g_fft_size.value==8192:
        test_config=test_config8192
        data_to_transmit=data_to_transmit8192
        coef_real = np.array(sg_helpers.coef_real,np.int32)
        coef_imag = np.array(sg_helpers.coef_imag,np.int32)

    else:
        test_config=test_config16k
        data_to_transmit=data_to_transmit16k
        coef_real = np.array(sg_helpers.coef_real16k,np.int32)
        coef_imag = np.array(sg_helpers.coef_imag16k,np.int32)
    #dbg_ifftproc0 = AxiStreamSink(bus=AxiStreamBus.from_prefix(dut, prefix="dbg_ifftproc0_in"), clock=dut.dsp_clk, reset=dut.uut.dsp_reset)
    #dbg_ifftproc0.log.setLevel(logging.WARN)
    #dbg_ifftproc1 = AxiStreamSink(bus=AxiStreamBus.from_prefix(dut, prefix="dbg_ifftproc1_in"), clock=dut.dsp_clk, reset=dut.uut.dsp_reset)
    #dbg_ifftproc1.log.setLevel(logging.WARN)
    #dbg_ifftproc2 = AxiStreamSink(bus=AxiStreamBus.from_prefix(dut, prefix="dbg_ifftproc2_in"), clock=dut.dsp_clk, reset=dut.uut.dsp_reset)
    #dbg_ifftproc2.log.setLevel(logging.WARN)
    #dbg_ifftproc3 = AxiStreamSink(bus=AxiStreamBus.from_prefix(dut, prefix="dbg_ifftproc3_in"), clock=dut.dsp_clk, reset=dut.uut.dsp_reset)
    #dbg_ifftproc3.log.setLevel(logging.WARN)
#
    #dbg_ifftinproc0 = AxiStreamSink(bus=AxiStreamBus.from_prefix(dut, prefix="dbg_ifftin0_axis"), clock=dut.dsp_clk, reset=dut.uut.dsp_reset)
    #dbg_ifftinproc1 = AxiStreamSink(bus=AxiStreamBus.from_prefix(dut, prefix="dbg_ifftin1_axis"), clock=dut.dsp_clk, reset=dut.uut.dsp_reset)
    #dbg_ifftinproc2 = AxiStreamSink(bus=AxiStreamBus.from_prefix(dut, prefix="dbg_ifftin2_axis"), clock=dut.dsp_clk, reset=dut.uut.dsp_reset)
    #dbg_ifftinproc3 = AxiStreamSink(bus=AxiStreamBus.from_prefix(dut, prefix="dbg_ifftin3_axis"), clock=dut.dsp_clk, reset=dut.uut.dsp_reset)
    #dbg_ifftinproc0.log.setLevel(logging.WARN)
    #dbg_ifftinproc1.log.setLevel(logging.WARN)
    #dbg_ifftinproc2.log.setLevel(logging.WARN)
    #dbg_ifftinproc3.log.setLevel(logging.WARN)
#
    #dbg_ifft0 = AxiStreamSink(bus=AxiStreamBus.from_prefix(dut, prefix="dbg_ifft0_axis"), clock=dut.dsp_clk, reset=dut.uut.dsp_reset)
    #dbg_ifft1 = AxiStreamSink(bus=AxiStreamBus.from_prefix(dut, prefix="dbg_ifft1_axis"), clock=dut.dsp_clk, reset=dut.uut.dsp_reset)
    #dbg_ifft2 = AxiStreamSink(bus=AxiStreamBus.from_prefix(dut, prefix="dbg_ifft2_axis"), clock=dut.dsp_clk, reset=dut.uut.dsp_reset)
    #dbg_ifft3 = AxiStreamSink(bus=AxiStreamBus.from_prefix(dut, prefix="dbg_ifft3_axis"), clock=dut.dsp_clk, reset=dut.uut.dsp_reset)
    #
    #dbg_ifft0.log.setLevel(logging.WARN)
    #dbg_ifft1.log.setLevel(logging.WARN)
    #dbg_ifft2.log.setLevel(logging.WARN)
    #dbg_ifft3.log.setLevel(logging.WARN)
#
#
    #
    #dbg_dec0 = AxiStreamSink(bus=AxiStreamBus.from_prefix(dut, prefix="dbg_dec0"), clock=dut.dsp_clk, reset=dut.uut.dsp_reset)
    #dbg_dec1 = AxiStreamSink(bus=AxiStreamBus.from_prefix(dut, prefix="dbg_dec1"), clock=dut.dsp_clk, reset=dut.uut.dsp_reset)
    #dbg_dec2 = AxiStreamSink(bus=AxiStreamBus.from_prefix(dut, prefix="dbg_dec2"), clock=dut.dsp_clk, reset=dut.uut.dsp_reset)
    #dbg_dec3 = AxiStreamSink(bus=AxiStreamBus.from_prefix(dut, prefix="dbg_dec3"), clock=dut.dsp_clk, reset=dut.uut.dsp_reset)        
    #
    #dbg_dec0.log.setLevel(logging.WARN)
    #dbg_dec1.log.setLevel(logging.WARN)
    #dbg_dec2.log.setLevel(logging.WARN)
    #dbg_dec3.log.setLevel(logging.WARN)
#
    #dbg_nco0 = AxiStreamSink(bus=AxiStreamBus.from_prefix(dut, prefix="dbg_nco0"), clock=dut.dsp_clk, reset=dut.uut.dsp_reset)
    #dbg_nco1 = AxiStreamSink(bus=AxiStreamBus.from_prefix(dut, prefix="dbg_nco1"), clock=dut.dsp_clk, reset=dut.uut.dsp_reset)
    #dbg_nco2 = AxiStreamSink(bus=AxiStreamBus.from_prefix(dut, prefix="dbg_nco2"), clock=dut.dsp_clk, reset=dut.uut.dsp_reset)
    #dbg_nco3 = AxiStreamSink(bus=AxiStreamBus.from_prefix(dut, prefix="dbg_nco3"), clock=dut.dsp_clk, reset=dut.uut.dsp_reset)        
    #
    #dbg_nco0.log.setLevel(logging.WARN)
    #dbg_nco1.log.setLevel(logging.WARN)
    #dbg_nco2.log.setLevel(logging.WARN)
    #dbg_nco3.log.setLevel(logging.WARN)
#
    #dbg_ifftprocout0 = AxiStreamSink(bus=AxiStreamBus.from_prefix(dut, prefix="dbg_ifftproc0"), clock=dut.dsp_clk, reset=dut.uut.dsp_reset)
    #dbg_ifftprocout1 = AxiStreamSink(bus=AxiStreamBus.from_prefix(dut, prefix="dbg_ifftproc1"), clock=dut.dsp_clk, reset=dut.uut.dsp_reset)
    #dbg_ifftprocout2 = AxiStreamSink(bus=AxiStreamBus.from_prefix(dut, prefix="dbg_ifftproc2"), clock=dut.dsp_clk, reset=dut.uut.dsp_reset)
    #dbg_ifftprocout3 = AxiStreamSink(bus=AxiStreamBus.from_prefix(dut, prefix="dbg_ifftproc3"), clock=dut.dsp_clk, reset=dut.uut.dsp_reset)   
    #dbg_ifftprocout0.log.setLevel(logging.WARN)
    #dbg_ifftprocout1.log.setLevel(logging.WARN)
    #dbg_ifftprocout2.log.setLevel(logging.WARN)
    #dbg_ifftprocout3.log.setLevel(logging.WARN)
#
#
    axis_source = AxiStreamSource(bus=AxiStreamBus.from_prefix(dut, prefix="input_message"), clock=dut.dsp_clk, reset=dut.uut.dsp550_reset)
    axis_source.log.setLevel(logging.WARN)
#
#
    #axis_sinkfftin = AxiStreamSink(bus=AxiStreamBus.from_prefix(entity=dut,prefix="fftin"),clock=dut.dsp_clk, reset=dut.uut.dsp_reset)
    #axis_sinkfftin.log.setLevel(logging.WARN)
    #
    #axis_sinkfftout = AxiStreamSink(bus=AxiStreamBus.from_prefix(entity=dut,prefix="dbg_fftout"),clock=dut.dsp_clk, reset=dut.uut.dsp_reset)
    #axis_sinkfftout.log.setLevel(logging.WARN)

    axis_sinkout = AxiStreamSink(bus=AxiStreamBus.from_prefix(entity=dut,prefix="output_message"),clock=dut.dsp_clk, reset=dut.uut.dsp550_reset)
    axis_sinkout.log.setLevel(logging.WARN)
    axil_master = AxiLiteMaster(AxiLiteBus.from_prefix(entity=dut, prefix="aximm"),
                                dut.aximm_clk,
                                dut.aximm_reset)
    axil_master.write_if.log.setLevel(logging.WARN) # type: ignore
    axil_master.read_if.log.setLevel(logging.WARN) # type: ignore
    fnbase = f"sg_fullspeed_{dut.g_fft_size.value}_out.mat"
    if idle_inserter is not None:
        axis_source.set_pause_generator(idle_inserter())
        fnbase = f"sg_idle_{dut.g_fft_size.value}_out.mat"

    if backpressure_inserter is not None:
        axis_sinkout.set_pause_generator(backpressure_inserter[0]())
        fnbase = f"sg_backpres_{dut.g_fft_size.value}_out.mat"


    out_samples=test_config.sched_params.subbandconfig_ifft[0][0].subband_overlap[0]//(8192//512)
    out_samples_dec = out_samples
    if test_config.sched_params.subbandconfig_ifft[0][0].postifftdecimation[0]==1:
        out_samples_dec=out_samples//2
    elif test_config.sched_params.subbandconfig_ifft[0][0].postifftdecimation[0]==3:
        out_samples_dec=out_samples//4


    sink_taskA = cocotb.start_soon(check_odata(dut,axis_sinkout,test_config,data_to_transmit,fnbase,out_samples_dec,nco))  # pyright: ignore[reportAttributeAccessIssue]
    #sink_task_fftin = cocotb.start_soon(process_gen_packet(dut,axis_sinkfftin,test_config,data_to_transmit,"sg_fftin.mat",8192,1,12))
    #sink_task_fftout = cocotb.start_soon(process_gen_packet(dut,axis_sinkfftout,test_config,data_to_transmit,"sg_fftout.mat",8192,1,18))
#
    #sink_task_ifftproc0 = cocotb.start_soon(process_gen_packet(dut,dbg_ifftproc0,test_config,data_to_transmit,"sg_ifftprocin0.mat",512,4,18))
    #sink_task_ifftproc1 = cocotb.start_soon(process_gen_packet(dut,dbg_ifftproc0,test_config,data_to_transmit,"sg_ifftprocin1.mat",512,4,18))
    #sink_task_ifftproc2 = cocotb.start_soon(process_gen_packet(dut,dbg_ifftproc0,test_config,data_to_transmit,"sg_ifftprocin2.mat",512,4,18))
    #sink_task_ifftproc3 = cocotb.start_soon(process_gen_packet(dut,dbg_ifftproc0,test_config,data_to_transmit,"sg_ifftprocin3.mat",512,4,18))
    #
    #sink_task_ifftinproc0 = cocotb.start_soon(process_gen_packet(dut,dbg_ifftinproc0,test_config,data_to_transmit,"sg_ifftinproc0.mat",512,4,18))
    #sink_task_ifftinproc1 = cocotb.start_soon(process_gen_packet(dut,dbg_ifftinproc1,test_config,data_to_transmit,"sg_ifftinproc1.mat",512,4,18))
    #sink_task_ifftinproc2 = cocotb.start_soon(process_gen_packet(dut,dbg_ifftinproc2,test_config,data_to_transmit,"sg_ifftinproc2.mat",512,4,18))
    #sink_task_ifftinproc3 = cocotb.start_soon(process_gen_packet(dut,dbg_ifftinproc3,test_config,data_to_transmit,"sg_ifftinproc3.mat",512,4,18))    
    #
    #sink_task_ifft0 = cocotb.start_soon(process_gen_packet(dut,dbg_ifft0,test_config,data_to_transmit,"sg_ifft0.mat",512,4,18))
    #sink_task_ifft1 = cocotb.start_soon(process_gen_packet(dut,dbg_ifft1,test_config,data_to_transmit,"sg_ifft1.mat",512,4,18))
    #sink_task_ifft2 = cocotb.start_soon(process_gen_packet(dut,dbg_ifft2,test_config,data_to_transmit,"sg_ifft2.mat",512,4,18))
    #sink_task_ifft3 = cocotb.start_soon(process_gen_packet(dut,dbg_ifft3,test_config,data_to_transmit,"sg_ifft3.mat",512,4,18))    
#
    #sink_task_dec0 = cocotb.start_soon(process_gen_packet(dut,dbg_dec0,test_config,data_to_transmit,"sg_dec0.mat",out_samples_dec,4,18))
    #sink_task_dec1 = cocotb.start_soon(process_gen_packet(dut,dbg_dec1,test_config,data_to_transmit,"sg_dec1.mat",out_samples_dec,4,18))
    #sink_task_dec2 = cocotb.start_soon(process_gen_packet(dut,dbg_dec2,test_config,data_to_transmit,"sg_dec2.mat",out_samples_dec,4,18))
    #sink_task_dec3 = cocotb.start_soon(process_gen_packet(dut,dbg_dec3,test_config,data_to_transmit,"sg_dec3.mat",out_samples_dec,4,18))    
#
    #sink_task_nco0 = cocotb.start_soon(process_gen_packet(dut,dbg_nco0,test_config,data_to_transmit,"sg_nco0.mat",out_samples_dec,4,18))
    #sink_task_nco1 = cocotb.start_soon(process_gen_packet(dut,dbg_nco1,test_config,data_to_transmit,"sg_nco1.mat",out_samples_dec,4,18))
    #sink_task_nco2 = cocotb.start_soon(process_gen_packet(dut,dbg_nco2,test_config,data_to_transmit,"sg_nco2.mat",out_samples_dec,4,18))
    #sink_task_nco3 = cocotb.start_soon(process_gen_packet(dut,dbg_nco3,test_config,data_to_transmit,"sg_nco3.mat",out_samples_dec,4,18))  
#
    #sink_task_ifftprocout0 = cocotb.start_soon(process_gen_packet(dut,dbg_ifftprocout0,test_config,data_to_transmit,"sg_ifftprocout0.mat",out_samples_dec,4,18))
    #sink_task_ifftprocout1 = cocotb.start_soon(process_gen_packet(dut,dbg_ifftprocout1,test_config,data_to_transmit,"sg_ifftprocout1.mat",out_samples_dec,4,18))
    #sink_task_ifftprocout2 = cocotb.start_soon(process_gen_packet(dut,dbg_ifftprocout2,test_config,data_to_transmit,"sg_ifftprocout2.mat",out_samples_dec,4,18))
    #sink_task_ifftprocout3 = cocotb.start_soon(process_gen_packet(dut,dbg_ifftprocout3,test_config,data_to_transmit,"sg_ifftprocout3.mat",out_samples_dec,4,18))   
    await tb_load_roms(dut, nco)
    await sirius_helpers.release_axi_reset(axil_master,dbe_mm.ADDR_DBE_SUBBAND_GENERATOR_DBESUBBANDGENRESETGEN,dut)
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
    await Timer(time=Decimal(value=1000), unit="ns")


    
    coef_real = fftshift(coef_real)
    coef_imag = fftshift(coef_imag)
    if dut.g_ifft_size.value==512:
        coef_real = coef_real[3840:4352]
        coef_imag = coef_imag[3840:4352]
    else:
        coef_real = coef_real[7680:8704]
        coef_imag = coef_imag[7680:8704]       

    coef_real_unsigned = np.where(coef_real<0,coef_real+(2**18),coef_real)
    coef_imag_unsigned = np.where(coef_imag<0,coef_imag+(2**18),coef_imag)
    coefI = coef_real_unsigned.tolist()
    coefQ = coef_imag_unsigned.tolist()
    await sg_helpers.ifft_filt_write(axil_master,dut,dbe_mm.ADDR_DBE_SUBBAND_GENERATOR_IFFTPROCESSOR0,coefI,coefQ)
    await sg_helpers.ifft_filt_write(axil_master,dut,dbe_mm.ADDR_DBE_SUBBAND_GENERATOR_IFFTPROCESSOR1,coefI,coefQ)
    await sg_helpers.ifft_filt_write(axil_master,dut,dbe_mm.ADDR_DBE_SUBBAND_GENERATOR_IFFTPROCESSOR2,coefI,coefQ)
    await sg_helpers.ifft_filt_write(axil_master,dut,dbe_mm.ADDR_DBE_SUBBAND_GENERATOR_IFFTPROCESSOR3,coefI,coefQ)
    await Timer(time=Decimal(value=1000), unit="ns")

    for ov_bufidx in range(len(test_config.ovbuff_params.first_packet_sample_num)):
        await sg_helpers.start_overlap_buffer(axil_master=axil_master,
                                        dut=dut,baseaddr=0,
                                        FFTSize=test_config.ovbuff_params.packet_size,
                                        FFTPacketSamplesAcked=test_config.ovbuff_params.packet_samples_acked,
                                        FirstPacketStartTime=test_config.ovbuff_params.first_packet_sample_num[ov_bufidx],
                                        FFTScaleSchedule=test_config.ovbuff_params.fft_scale_sched[ov_bufidx],
                                        samples_per_word=test_config.ovbuff_params.samples_per_dword)
    error_task = cocotb.start_soon(check_errors(dut,axil_master,100)) # pyright: ignore[reportAttributeAccessIssue]
    await Timer(time=Decimal(value=1000), unit="ns")
    
    # Now we need to send the data over the AXI Bus
    input_packet_size = test_config.input_packet_size // test_config.ovbuff_params.samples_per_dword
    packets_to_sim = data_to_transmit.shape[0]//test_config.input_packet_size
    sample_count = test_config.data_start_timestamp
    
    link_valid = 1
    cc_flag = 0

    din_width = 12
    bytes_per_word =  (din_width*test_config.ovbuff_params.samples_per_dword*2)//8
    # convert to from signed 12-bit to unsigned 12-bit
    data_to_send_itemp =np.real(data_to_transmit)
    data_to_send_itemp = np.where(data_to_send_itemp<0,data_to_send_itemp+(2**din_width),data_to_send_itemp)
    data_to_send_qtemp = np.imag(data_to_transmit)
    data_to_send_qtemp = np.where(data_to_send_qtemp<0,data_to_send_qtemp+(2**din_width),data_to_send_qtemp)
    sample_idx = 0
    for input_packet in range(packets_to_sim):
        # Every output packet has been checked: no need to send the rest of the input
        if sink_taskA.done():
            break
        dut._log.info(f"Sending Packet {input_packet} packet_size = {input_packet_size} sample_count={sample_count}")
        for widx in range(input_packet_size+1):
            if widx==0:
                header = sg_helpers.gen_header_word(  sample_count=sample_count,
                                                samples_per_packet=input_packet_size*test_config.ovbuff_params.samples_per_dword,
                                                link_valid=link_valid,
                                                cc_flag=cc_flag,
                                                fft_scale_schedule=0)
                dut._log.info(f"Sending Header {header:#x} = {header}")
                dword=(header.to_bytes((test_config.ovbuff_params.samples_per_dword*3),'little'))

            else:
                # Data word
                word_to_send = 0
                for sidx in range(test_config.ovbuff_params.samples_per_dword):
                    data_to_send_i = int(data_to_send_itemp[sample_idx].astype(int))
                    data_to_send_q = int(data_to_send_qtemp[sample_idx].astype(int))
                    #if sample_idx<128:
                    #  print(f"sidx={sidx} sample_idx={sample_idx} i={data_to_send_i:#x} q={data_to_send_q:#x} i={data_to_send_i} q={data_to_send_q} orig values ds={data_to_send[sample_idx]}")
                    sample_idx = sample_idx + 1
                    data_to_send_iq = (data_to_send_i<<din_width) + data_to_send_q
                    #if sample_idx<129:
                    #  print(f"type {type(data_to_send_iq)} content {data_to_send_iq} content hex {data_to_send_iq:#x} to_sendi type {type(data_to_send_i)} to_sendiq type {type(data_to_send_iq)}")
                    word_to_send = word_to_send + (data_to_send_iq<<(sidx*(din_width*2)))
                    #print(f"data_to_send_iq={data_to_send_iq:#x} word_to_send={word_to_send:#x}")
                dword = dword + word_to_send.to_bytes(bytes_per_word,'little') # type: ignore
                sample_count = sample_count + test_config.ovbuff_params.samples_per_dword
        await axis_source.send(dword) # type: ignore
        await axis_source.wait()
        if dut.g_fft_size.value==8192:
            #Assume 725 clock
            for waitidx in range(7): 
                await RisingEdge(dut.dsp_clk)
        else:
            # assume 625 Clock
            for waitidx in range(3): 
                await RisingEdge(dut.dsp_clk)            
        # Prep for the next packet to transmit
        #if input_packet>20:
        #    cc_flag=0
        #if input_packet>25:
        #    link_valid=1

    #dut._log.info(f"Sent {datagen_result} packets Received {sink_result} Packets Successfully")       
    # The test only passes when the checker has seen all its packets. If the input runs out
    # first, this ends with a timeout instead of a pass with packets unchecked.
    await with_timeout(sink_taskA, 100, 'us')
    cocotb.pass_test("Test passed.")

logging.basicConfig(level=logging.WARN)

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

def create_config(fftsize,ifftsize):
    
    
    output_bits = 18
    fftsize_log2 = np.log2(fftsize)
    fftsize_log2 = int(fftsize_log2.astype(int))

    ifftsize_log2 = np.log2(ifftsize)
    ifftsize_log2 = int(ifftsize_log2.astype(int))

    fftscale_sched = 0
    for stage in range(0,fftsize_log2):
        if (stage % 2)==1:
            fftscale_sched = fftscale_sched + 2**stage
        # scale at Stage 0
        #if stage==0:
        #    fftscale_sched = fftscale_sched + 2**stage
        #if stage==2:
        #    fftscale_sched = fftscale_sched + 2**stage

    fftscale_schedB = 0
    for stage in range(0,fftsize_log2):
        if (stage % 2)==1:
            fftscale_schedB = fftscale_schedB + 2**stage
        # scale at Stage 0
        #if stage==0:
        #    fftscale_schedB = fftscale_schedB + 2**stage
        #if stage==2:
        #    fftscale_schedB = fftscale_schedB + 2**stage
        #if stage==4:
        #    fftscale_schedB = fftscale_schedB + 2**stage
    ifftscale_sched = 0
    for stage in range(0,ifftsize_log2):
        if (stage % 2)==1:
            ifftscale_sched = ifftscale_sched + 2**stage
        # scale at Stage 0
        #if stage==0:
        #    ifftscale_sched = ifftscale_sched + 2**stage
        #if stage==2:
        #    ifftscale_sched = ifftscale_sched + 2**stage
    ifftscale_schedB = 0
    for stage in range(0,ifftsize_log2):
        if (stage % 2)==1:
            ifftscale_schedB = ifftscale_schedB + 2**stage
        # scale at Stage 0
        #if stage==0:
        #    ifftscale_schedB = ifftscale_schedB + 2**stage
        #if stage==2:
        #    ifftscale_schedB = ifftscale_schedB + 2**stage
        #if stage==4:
        #    ifftscale_schedB = ifftscale_schedB + 2**stage

    # Output packets checked on each of the 16 channels. Simulating the design takes about half a
    # minute of run time for a packet, so the normal run checks 4 and run.py --long checks 32.
    packets_to_check = 32 if os.environ.get("SIRIUS_LONG_TESTS") == "1" else 4
    # A few more go in than are checked, so that the last checked packet comes out
    packets_to_sim = packets_to_check + 8
    if fftsize==8192:
        overlap=6144
    else:
        overlap=14336
    subband_configifft0 = sirius_helpers.sg_sched_subband_config(stream_num=[0x0,0x4,0x8,0xc],
                                                ifft_scale_sched=[ifftscale_sched,ifftscale_schedB,ifftscale_sched,ifftscale_schedB],
                                                ifft_size=[ifftsize_log2,ifftsize_log2,ifftsize_log2,ifftsize_log2],
                                                postifftgain=[0x10000,0x10000,0x10000,0x10000],
                                                ncofreq=[0x0,0x12321,0xDEADBEEF,0xFEEDBEEF],
                                                ncophase=[0x567890123,0x678901234,0x789012345,0x890123456],
                                                nco_dither=[0x0,0x0,0x0,0x0],
                                                subband_center=[1000*(2**(fftsize_log2-13)),1900*(2**(fftsize_log2-13)),2800*(2**(fftsize_log2-13)),3700*(2**(fftsize_log2-13))],
                                                subband_overlap=[overlap,overlap,overlap,overlap],
                                                outputgain=[0x8000,0x8000,0x8000,0x8000],
                                                postifftdecimation=[1,1,1,1],
                                                ethquantize=[0,0,0,0])
    subband_configifft1 = sirius_helpers.sg_sched_subband_config(stream_num=[0x1,0x5,0x9,0xd],
                                                ifft_scale_sched=[ifftscale_sched,ifftscale_schedB,ifftscale_sched,ifftscale_schedB],
                                                ifft_size=[ifftsize_log2,ifftsize_log2,ifftsize_log2,ifftsize_log2],
                                                postifftgain=[0x10000,0x10000,0x10000,0x10000],
                                                ncofreq=[0x0,0x523424,0x23423,0x125343],
                                                ncophase=[0x789012345,0x567890123,0x678901234,0x890123456],
                                                nco_dither=[0x0,0x0,0x0,0x0],
                                                subband_center=[1224*(2**(fftsize_log2-13)),2124*(2**(fftsize_log2-13)),3024*(2**(fftsize_log2-13)),3924*(2**(fftsize_log2-13))],
                                                subband_overlap=[overlap,overlap,overlap,overlap],
                                                outputgain=[0x8000,0x8000,0x8000,0x8000],
                                                postifftdecimation=[1,1,1,1],
                                                ethquantize=[0,0,0,0])
    subband_configifft2 = sirius_helpers.sg_sched_subband_config(stream_num=[0x2,0x6,0xA,0xe],
                                                ifft_scale_sched=[ifftscale_sched,ifftscale_schedB,ifftscale_sched,ifftscale_schedB],
                                                ifft_size=[ifftsize_log2,ifftsize_log2,ifftsize_log2,ifftsize_log2],
                                                postifftgain=[0x10000,0x10000,0x10000,0x10000],
                                                ncofreq=[0x0,0x0,0x0,0x0],
                                                ncophase=[0x678901234,0x567890123,0x789012345,0x890123456],
                                                nco_dither=[0x0,0x0,0x0,0x0],
                                                subband_center=[1452*(2**(fftsize_log2-13)),2352*(2**(fftsize_log2-13)),3252*(2**(fftsize_log2-13)),4152*(2**(fftsize_log2-13))],
                                                subband_overlap=[overlap,overlap,overlap,overlap],
                                                outputgain=[0x8000,0x8000,0x8000,0x8000],
                                                postifftdecimation=[1,1,1,1],
                                                ethquantize=[0,0,0,0])
    subband_configifft3 = sirius_helpers.sg_sched_subband_config(stream_num=[0x3,0x7,0xb,0xf],
                                                ifft_scale_sched=[ifftscale_sched,ifftscale_schedB,ifftscale_sched,ifftscale_schedB],
                                                ifft_size=[ifftsize_log2,ifftsize_log2,ifftsize_log2,ifftsize_log2],
                                                postifftgain=[0x10000,0x10000,0x10000,0x10000],
                                                ncofreq=[0x0,0x0,0x0,0x0],
                                                ncophase=[0x890123456,0x678901234,0x789012345,0x567890123],
                                                nco_dither=[0x0,0x0,0x0,0x0],
                                                subband_center=[1676*(2**(fftsize_log2-13)),2576*(2**(fftsize_log2-13)),3476*(2**(fftsize_log2-13)),4376*(2**(fftsize_log2-13))],
                                                subband_overlap=[overlap,overlap,overlap,overlap],
                                                outputgain=[0x8000,0x8000,0x8000,0x8000],
                                                postifftdecimation=[1,1,1,1],
                                                ethquantize=[0,0,0,0])
    subbandconfig_ifft_basic =[[subband_configifft0,subband_configifft1,subband_configifft2,subband_configifft3]]
    sg_sched_params = sirius_helpers.sg_sched_params(packets_to_sim=packets_to_sim,
                                                    packets_to_check=[packets_to_check],
                                                    bank_timeswap=[0x9000],
                                                    bank_id = [0],
                                                    subbandconfig_ifft=subbandconfig_ifft_basic
                                                    )
    ovbuf_params = sirius_helpers.sg_ovbuff_params(packets_to_sim=packets_to_sim,
                                                packets_to_check=packets_to_check,
                                                first_packet_sample_num=[0x9000,0x19000],
                                                fft_scale_sched=[fftscale_sched,fftscale_schedB],
                                                packet_samples_acked=overlap,
                                                packet_size=fftsize)

    basic_config = sirius_helpers.sg_demo_params(ovbuf_params=ovbuf_params,
                                                sched_params=sg_sched_params
                                                )
    return basic_config

def create_data(fftsize,ifftsize):
    input_bits = 12
    approx_ffts_to_execute = 128
    fftsize_log2 = np.log2(fftsize)
    fftsize_log2 = int(fftsize_log2.astype(int))
    d_indices = np.arange(0,approx_ffts_to_execute*(2**fftsize_log2))
    # Generate multiple cws with 12-bits
    # we're going to put a cw at head subband.
    # we have subbands centered at:
    # 1000 1225 1450 1675 1900 2125 2350 2575 2800 3025 3250 3475 3700 3925 4150 4375 
    # To convert those to frequency we can do:
    # ((cell-4096) /8192) * 8e9
    # or    -3023   -2804   -2584   -2364   -2145   -1925   -1705
    #   -1485   -1266   -1046    -826    -606    -387    -167
    #      53     272
    #freq =[-3053,-2814,-2534,-2374,-2147,-1922,-1715,-1482,-1264,-1042,-823,-616,-357,-177,83,232]
    #amp = [250,200,150,100,50,25,38,62,75,85,112,125,135,165,175,180]
    freq = [-2814,-2534]
    amp = [100,50]
    data = np.zeros(d_indices.shape)
    for idx in range(len(freq)):
        data = data + amp[idx]*np.exp(1.0j * 2*np.pi * d_indices*(freq[idx]/8000))

    # A fixed seed: every run gets the same noise, so a failure can be repeated
    noise = np.random.default_rng(20250110).normal(0, 5.5, size=(data.shape[0]))
    data = data + noise

    data_to_transmit = roundsat(data,1,input_bits-1,0,1,1,1)
    return data_to_transmit



wordsPerPacket = 16
headerWords = 1
trailerWords = 1
dataWordsPerPacket = wordsPerPacket - headerWords - trailerWords
samplesPerWord = 16
samplesPerPacket = dataWordsPerPacket * samplesPerWord
bitsPerIQ = 18

# Info about the NCO itself
phaseAccumBits = 36
lutTableDepthLog = 12
ditherScalarLog = 36-12-2+1
ditherPrngMaxPhaseBits = 8

#####################
# Create NCO Model
#####################
# Defer loading the ROMs until testbench is up and running
# Load ROMs from testbench top level
nco = DbeSubbandGeneratorNco(samplesPerWord, bitsPerIQ, phaseAccumBits, lutTableDepthLog, ditherScalarLog, ditherPrngMaxPhaseBits, hdlFullCosineLut=None, hdlFullSineLut=None) # pyright: ignore[reportArgumentType]


basic_config8192 = create_config(8192,512)
data_to_transmit8192 = create_data(8192,512)
basic_config16k = create_config(16384,1024)
data_to_transmit16k = create_data(16384,1024)
parameterize_test(sg_demo_test,"BasicSubbandGenerator_pause_everyother",basic_config8192,basic_config16k,data_to_transmit8192,data_to_transmit16k,nco,cycle_pause_everyother,None)
parameterize_test(sg_demo_test,"BasicSubbandGenerator_fullspeed",basic_config8192,basic_config16k,data_to_transmit8192,data_to_transmit16k,nco,None,None)

#parameterize_test(sg_scheduler_test,"SchedulerPauseInput16",basic_config_div2,cycle_pause_16,None)
#parameterize_test(sg_scheduler_test,"SchedulerPauseOutput16",basic_config,None,[cycle_pause_16,cycle_pause_16,cycle_pause_16,cycle_pause_16])
#parameterize_test(sg_scheduler_test,"SchedulerPauseInputEveryOther",basic_config,cycle_pause_everyother,None)
#parameterize_test(sg_scheduler_test,"SchedulerPauseoutputEveryOther",basic_config,None,[cycle_pause_everyother,cycle_pause_everyother,cycle_pause_everyother,cycle_pause_everyother])
#parameterize_test(sg_scheduler_test,"SchedulerNoWaitSwapping",swapping_config,None,None)

set_top_level(top_level="dbe_subband_generator_demo_cocotb_1_0", top_level_type="entity", top_level_library="siriushdl")


