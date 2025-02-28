#--------------------------------------------------------------------------------
#--
#-- Unit name:  cocotb_dbe_subband_generator_ifft_processor_1_0
#-- Created by: Matthew Schiller
#-- Created on: Feb 13, 2025
#-- Description: CoCoTB Testbench for subband generator IFFT Processor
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
from sirius_hdl_coco_helpers_1_0 import reset_dut,sg_sched_params,release_axi_reset,sg_sched_subband_config
from cocotb_subband_generator_helpers import gen_header_word,ifft_filt_write,subband_config_write,start_scheduler
import dbe_proto_top_consts as dbe_mm
import logging
import itertools
import numpy as np
from casper_r2sdf_fft import twiddle_gen,pfft,roundsat
from scipy import io
from scipy.fft import fft, ifft,fftshift
import math

def ifft_proc_model(coefI,coefQ,datain,scale_sched,decim,len_out_data,post_ifft_gain,idx):
    # datain is assumed to be 512 (or ifftsize long)
    fftsize_log2 = int(math.log2(len(coefI)))
    bandpasscoef = np.array(coefI).astype(np.complex128)
    bandpasscoef.imag = np.array(coefQ)
    bandpass_filt_input = datain * bandpasscoef
    #print(f"datain real = {np.max(np.abs(np.real(datain)))} datain imag = {np.max(np.abs(np.real(datain)))}")
    #print(f"bandpasscoef real = {np.max(np.abs(np.real(bandpasscoef)))} bandpasscoef imag = {np.max(np.abs(np.imag(bandpasscoef)))}")
    #print(f"bandpass_filt_input real = {np.max(np.abs(np.real(bandpass_filt_input)))} bandpass_filt_input imag = {np.max(np.abs(np.imag(bandpass_filt_input)))}")
    #print(f"Implementing rounding for Bandpass Input")
    bandpass_roundsat = roundsat(bandpass_filt_input/131072,1,17,0,1,1,1)
    g_bits_to_round_off = np.zeros(fftsize_log2)
    g_output_width = 18 * np.ones(fftsize_log2)
    for bit_idx in range(0,fftsize_log2):
        bit = (scale_sched >> bit_idx) & 1
        if bit==1:
            g_bits_to_round_off[bit_idx]=1
        else:
            g_bits_to_round_off[bit_idx]=0

    ifft_out,stagedebug = pfft(np.fft.fftshift(bandpass_roundsat),fftsize_log2,18,1,1,g_output_width,g_bits_to_round_off,1,0,1,True,"./")
    
    if decim==1:
        ifft_out = ifft_out[0:len_out_data:2]
    elif decim==3:
        ifft_out = ifft_out[0:len_out_data:4]
    else:
        ifft_out = ifft_out[0:len_out_data:1]
    #print(f"Type ifft_out {type(ifft_out)} type postifftgain {type(post_ifft_gain)} postifftgain {post_ifft_gain} ")
    #print(f"ifft_out max = {np.max(ifft_out)} ifft_out min = {np.min(ifft_out)}")
    ifft_gain_applied = ifft_out * post_ifft_gain 
    #print(f"ifft_gain_applied max = {np.max(ifft_gain_applied)} ifft_gain_applied min = {np.min(ifft_gain_applied)}")
    #print(f"Implementing rounding for ifft_proc_out")
    ifft_proc_out = roundsat(ifft_gain_applied/65536,1,17,0,1,1,1)

    if idx<2:
        matdict = {}
        matdict['ifft_proc_out'] = ifft_proc_out
        matdict['ifft_gain_applied'] = ifft_gain_applied
        matdict['post_ifft_gain'] = post_ifft_gain
        matdict['bandpass_roundsat'] = bandpass_roundsat
        matdict['ifft_out'] = ifft_out
        matdict['bandpass_filt_input'] = bandpass_filt_input
        matdict['bandpasscoef'] = bandpasscoef
        matdict['datain'] = datain
        io.savemat(f'ifft_proc_model_debug{idx}.mat', matdict)
    return ifft_proc_out

async def check_ifft_proc_out(dut,axis_sink,test_config:sg_sched_params,coefI,coefQ,data_to_send):
    idx:int = 0
    # We expect more packets
    #packetidx:int = 0
    sample_count = test_config.init_sample_count # initialize the sample count to a non-zero value, that is a multiple of 16.
    input_packet_size = test_config.packet_size * test_config.samples_per_dword 
    link_valid = 0
    cc_flag = 1
    bytes_per_word = (test_config.samples_per_dword * 36)//8
    bnk_id = 0
    sinkid = 0
    sbidx = 0
    dout_width = 18
    samp_mask = (2**dout_width)-1
    out_samples=test_config.subbandconfig_ifft[bnk_id][sinkid].subband_overlap[sbidx]//(8192//512)
    if test_config.subbandconfig_ifft[bnk_id][sinkid].postifftdecimation[sbidx]==1:
        out_samples=out_samples//2
    elif test_config.subbandconfig_ifft[bnk_id][sinkid].postifftdecimation[sbidx]==3:
        out_samples=out_samples//4
    vhdl_cdata = np.zeros([test_config.packets_to_check[0],out_samples],np.complex128)
    compare_data = np.zeros([test_config.packets_to_check[0],out_samples],np.complex128)
    dstart = 0
    
    for idx in range(test_config.packets_to_check[0]):
        frame=await axis_sink.recv()
        print(f"IFFT Proc Out Packet {idx} of {test_config.packets_to_check[0]}")
        # This loop loops over input packets, each subband should be a subset of the larger frame.
        #print(f"Bnkid={bnk_id} bank_id={test_config.bank_id} sample_count={sample_count} bnktimestamp={test_config.bank_timeswap}")
        message = frame.tdata

        # default to overlap size, but override if decimating.
        #print(f"outsample={out_samples}  overlap={test_config.subbandconfig_ifft[bnk_id][sinkid].subband_overlap[sbidx]} dec={test_config.subbandconfig_ifft[bnk_id][sinkid].postifftdecimation[sbidx]}")
        expected_header_int = gen_header_word( sample_count=sample_count,
                                        samples_per_packet=out_samples,
                                        fft_scale_schedule=0,
                                        link_valid=link_valid,
                                        cc_flag=cc_flag,
                                        stream_number=3735928559,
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
        assert len(message)==bytes_per_word*(2+(out_samples//test_config.samples_per_dword)),f" Packet {idx} from {sinkid} using bankid {bnk_id} unexpected length"
        rcved_header = message[0:bytes_per_word]
        rcved_header_int = int.from_bytes(rcved_header,'little',signed=False)
        
        dend = dstart + input_packet_size
        print(f"Getting compare data dstart={dstart} dend={dend}")
        pydata = np.squeeze(ifft_proc_model(coefI,coefQ,data_to_send[dstart:dend],test_config.subbandconfig_ifft[bnk_id][sinkid].ifft_scale_sched[sbidx],test_config.subbandconfig_ifft[bnk_id][sinkid].postifftdecimation[sbidx],test_config.subbandconfig_ifft[bnk_id][sinkid].subband_overlap[sbidx]//(8192//512),test_config.subbandconfig_ifft[bnk_id][sinkid].postifftgain[sbidx],idx))
        dstart = dstart + test_config.subbandconfig_ifft[bnk_id][sinkid].subband_overlap[sbidx]//(8192//512)
        #print(f"pydata.shape = {pydata.shape} compare_data.shape = {compare_data.shape}")
        compare_data[idx,:] = pydata

        assert rcved_header==expected_header_bytes,f"pckidx = {idx} sbidx={sbidx} Sinkid={sinkid} Header not expected\n received {rcved_header_int:#x}\n expected {expected_header_int:#x}"
        for widx in range(out_samples//test_config.samples_per_dword):
            expected_word_int:int = 0
            # skip the header word in our indexing.
            hex_to_check = message[(widx+1)*bytes_per_word:(widx+2)*bytes_per_word]
            int_to_check = int.from_bytes(hex_to_check,'little',)
            # now we need to convert to dout_width samples and store it as a variable
            for sidx in range(test_config.samples_per_dword):
                vhdli = (int_to_check>>((sidx*(dout_width*2))+dout_width))&(samp_mask)
                vhdlq = (int_to_check>>((sidx*(dout_width*2))))&(samp_mask)
                # convert back to signed integers
                if vhdli>=(2**(dout_width-1)):
                    vhdli = vhdli - (2**dout_width)
                if vhdlq>=(2**(dout_width-1)):
                    vhdlq = vhdlq - (2**dout_width)
                #if dut.g_bitrevoutput.value:
                #    # when in g_bitrevoutput=true the fft data comes out as "blocks" of normal order eg for 8192 mode
                #    # W0 - FFTcell 0-511
                #    # W1 - FFTcell 512-1023
                #    # etc.
                #    # So the first word of a packet is fftcells 0,512,1024,1536,2048,etc.
                #    vhdl_cdata[packetidx,sidx*input_packet_size+widx]=vhdli + 1j*vhdlq
                #else:
                #    # For  bitrev, the data comes out as you'd expect (in need of bitrevorder fixing later)
                #    # with adjacent cell being together
                #print(f"Generating output data {idx} - {sidx+widx*test_config.samples_per_dword}")
                vhdl_cdata[idx,sidx+widx*test_config.samples_per_dword]=vhdli + 1j*vhdlq

        matdict = {}
        matdict['vhdl_cdata'] = vhdl_cdata
        matdict['compare_data'] = compare_data
        io.savemat('ifft_testout.mat', matdict)
        assert  np.array_equal(compare_data[idx,:],vhdl_cdata[idx,:]),f"Compare data does not match vhdl"
        sample_count = sample_count + test_config.subbandconfig_ifft[bnk_id][sinkid].subband_overlap[sbidx]
        if idx>20:
            cc_flag=0
        if idx>25:
            link_valid=1
    #matdict = {}
    #matdict['vhdl_cdata'] = vhdl_cdata
    #matdict['compare_data'] = compare_data
    #io.savemat('ifft_testout.mat', matdict)
    return idx


async def gen_ifft_proc_in(dut,axis_source,test_config:sg_sched_params,data_to_send):
    sample_count = test_config.init_sample_count # initialize the sample count to a non-zero value, that is a multiple of 16.
    packets_to_sim    = test_config.packets_to_sim
    input_packet_size = test_config.packet_size
    samples_per_dword = test_config.samples_per_dword 
    link_valid = 0
    cc_flag = 1
    bnk_id = 0
    sinkid = 0
    sbidx = 0
    init_count = test_config.init_sample_count
    din_width = 18
    # convert to from signed 18-bit to unsigned 18-bit
    data_to_send_itemp = np.real(data_to_send)
    data_to_send_itemp = np.where(data_to_send_itemp<0,data_to_send_itemp+(2**din_width),data_to_send_itemp)
    data_to_send_qtemp = np.imag(data_to_send)
    data_to_send_qtemp = np.where(data_to_send_qtemp<0,data_to_send_qtemp+(2**din_width),data_to_send_qtemp)
    dstart= 0
    for input_packet in range(packets_to_sim):
      dend = dstart+input_packet_size*samples_per_dword
      parsed_data_itemp = data_to_send_itemp[dstart:dend]
      parsed_data_qtemp = data_to_send_qtemp[dstart:dend]
      
      dut._log.info(f"Sending Input Packet {input_packet} init_count={init_count} sample_count={sample_count} dstart={dstart} dend={dend}")
      dstart = dstart + test_config.subbandconfig_ifft[bnk_id][sinkid].subband_overlap[sbidx]//(8192//512)
      for widx in range(input_packet_size+2):
          if widx==0:
              init_count = sample_count
              header = gen_header_word( sample_count=sample_count,
                                            samples_per_packet=2**(test_config.subbandconfig_ifft[bnk_id][sinkid].ifft_size[sbidx]),
                                            fft_scale_schedule=0,
                                            link_valid=link_valid,
                                            cc_flag=cc_flag,
                                            stream_number=3735928559,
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
              dut._log.info(f"Sending Header {header:#x} = {header}")
              dword=(header.to_bytes(((samples_per_dword*36)//8),'little'))
          elif widx==input_packet_size+1:
              #Trailer word
              word_to_send = 0
              dword =dword + (word_to_send.to_bytes(((samples_per_dword*36)//8),'little')) # type: ignore
              sample_count = init_count + test_config.subbandconfig_ifft[bnk_id][sinkid].subband_overlap[sbidx]
          else:
              # Data word
              word_to_send = 0
              for sidx in range(samples_per_dword):
                  datai = int(parsed_data_itemp[(sample_count-init_count)+sidx].astype(int))
                  dataq = int(parsed_data_qtemp[(sample_count-init_count)+sidx].astype(int))
                  data_to_send = (datai<<18) + (dataq)
                  word_to_send = word_to_send + (data_to_send<<(sidx*36))
              dword = dword + word_to_send.to_bytes(((samples_per_dword*36)//8),'little') # type: ignore
              sample_count = sample_count + samples_per_dword
      #matdict = {}
      #matdict['parsed_data_itemp'] = parsed_data_itemp
      #matdict['parsed_data_qtemp'] = parsed_data_qtemp
      #io.savemat(f'ifft_pckin{input_packet}.mat', matdict)
      #print(f"pck={dword}") # type: ignore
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
    axis_sink = AxiStreamSink(bus=AxiStreamBus.from_prefix(entity=dut,prefix="output_message"),clock=dut.dsp_clk, reset=dut.dsp_reset)

    axis_sink.log.setLevel(logging.WARN)


    axil_master = AxiLiteMaster(AxiLiteBus.from_prefix(entity=dut, prefix="aximm"),
                                dut.aximm_clk,
                                dut.aximm_reset)

    if idle_inserter is not None:
        axis_source.set_pause_generator(idle_inserter())
    if backpressure_inserter is not None:
        axis_sink.set_pause_generator(backpressure_inserter[0]())

    await reset_dut(resetsig=dut.aximm_reset,clksig=dut.aximm_clk, duration_ns=500)
    dut._log.info(f"Releasing AXI Resets")
    await release_axi_reset(axil_master,dbe_mm.ADDR_DBE_SUBBAND_GENERATOR_DBESUBBANDGENRESETGEN,dut)
    #for bankidx in range(len(test_config.subbandconfig_ifft)):
    #    for ifftidx in range(len(test_config.subbandconfig_ifft[0])):
    #        await subband_config_write(axil_master=axil_master,
    #                                dut=dut,
    #                                baseaddr=0,
    #                                bankid=bankidx,
    #                                ifftprocnum=ifftidx,
    #                                config=test_config.subbandconfig_ifft[bankidx][ifftidx])

    #for bidx in range(len(test_config.bank_id)):
    #    await start_scheduler(axil_master=axil_master,
    #                        dut=dut,
    #                        baseaddr=0,
    #                        bankid=test_config.bank_id[bidx],
    #                        timestamp=test_config.bank_timeswap[bidx])
    coef_real = [131071,124832,106769,78757,43657,4960,-33611,-68486,-96574,-115499,-123739,-120691,-106666,-82858,-51266,-14585,23963,60865,92613,116058,128764,129323,117555,94571,62665,25042,-14552,-52266,-84555,-108523,-122158,-124440,-115361,-95854,-67676,-33271,4401,42053,76305,103951,122266,129304,124164,107150,79802,44768,5518,-34045,-70035,-99014,-118339,-126394,-122679,-107773,-83205,-51264,-14792,23041,58951,89765,112656,125395,126583,115856,94001,62949,25635,-14297,-52888,-86315,-111324,-125582,-127897,-118286,-97894,-68808,-33799,3952,41126,74509,101200,118817,125679,120974,104893,78693,44658,5942,-33720,-70408,-100452,-120865,-129685,-126181,-110893,-85508,-52620,-15401,22725,58398,88565,110673,122817,123853,113507,92450,62345,25801,-13777,-52476,-86282,-111575,-125625,-127009,-115857,-93866,-64073,-30393,2968,32144,54163,67313,71288,67075,56644,42504,27230,13045,1531,-6496,-10951,-12321,-11441,-9250,-6597,-4114,-2165,-867,-157,123,154,86,14,-23,-25,-9,6,10,5,-2,-6,-2,8,19,26,25,17,8,1,0,5,14,21,25,22,14,4,-3,-5,-1,6,14,19,18,12,2,-6,-10,-9,-3,5,11,14,11,3,-6,-13,-15,-12,-6,3,8,10,5,-2,-11,-17,-19,-15,-7,1,6,7,2,-6,-14,-20,-21,-17,-9,-1,4,4,0,-8,-16,-22,-22,-18,-11,-3,2,3,-1,-9,-17,-23,-24,-20,-12,-4,1,2,-2,-10,-18,-24,-25,-21,-14,-6,0,1,-2,-10,-18,-24,-25,-22,-15,-7,-1,1,-2,-9,-17,-24,-26,-23,-16,-8,-2,1,-2,-8,-17,-23,-26,-24,-18,-10,-3,0,-1,-7,-15,-23,-26,-25,-19,-11,-4,0,-1,-6,-14,-22,-26,-26,-21,-13,-5,0,0,-5,-13,-21,-26,-26,-22,-14,-6,-1,0,-4,-11,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-5,-1,-1,-5,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-23,-17,-8,-2,0,-3,-9,-17,-24,-27,-25,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-5,0,-1,-6,-14,-21,-26,-26,-22,-14,-6,-1,0,-4,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-19,-12,-4,0,-1,-6,-14,-22,-26,-26,-21,-13,-6,-1,0,-5,-12,-20,-26,-27,-23,-15,-7,-2,0,-3,-10,-18,-25,-27,-24,-17,-9,-3,0,-2,-8,-16,-23,-27,-25,-19,-11,-4,0,-1,-7,-14,-22,-26,-26,-21,-13,-6,-1,0,-5,-12,-20,-26,-26,-23,-15,-7,-1,0,-3,-10,-18,-25,-27,-24,-17,-9,-3,0,-2,-8,-17,-23,-27,-25,-19,-11,-4,0,-1,-7,-14,-22,-26,-26,-21,-13,-5,-1,0,-5,-12,-20,-26,-26,-22,-15,-7,-1,0,-3,-10,-18,-25,-27,-24,-17,-9,-2,0,-2,-8,-17,-23,-27,-25,-19,-11,-4,0,-1,-7,-14,-22,-26,-26,-21,-13,-5,-1,0,-5,-12,-20,-26,-26,-22,-15,-7,-1,0,-3,-10,-18,-25,-27,-24,-17,-9,-2,0,-2,-8,-16,-23,-27,-25,-19,-11,-4,0,-1,-7,-14,-22,-26,-26,-21,-13,-5,-1,0,-5,-12,-20,-26,-26,-22,-15,-7,-1,0,-3,-10,-18,-25,-27,-24,-17,-9,-3,0,-2,-8,-16,-23,-27,-25,-19,-11,-4,0,-1,-6,-14,-22,-26,-26,-21,-13,-5,-1,0,-5,-12,-20,-25,-26,-22,-15,-7,-1,0,-3,-10,-18,-24,-27,-24,-17,-9,-3,0,-2,-8,-16,-23,-27,-25,-19,-11,-4,0,-1,-6,-14,-22,-26,-26,-21,-13,-6,-1,0,-5,-12,-20,-25,-26,-23,-15,-7,-2,0,-3,-10,-18,-24,-27,-24,-17,-9,-3,0,-2,-8,-16,-23,-27,-25,-19,-11,-4,0,-1,-6,-14,-22,-26,-26,-21,-13,-6,-1,0,-5,-12,-20,-25,-26,-23,-15,-7,-2,0,-3,-10,-18,-24,-27,-24,-17,-9,-3,0,-2,-8,-16,-23,-27,-25,-19,-11,-4,0,-1,-6,-14,-22,-26,-26,-21,-14,-6,-1,0,-5,-12,-20,-25,-26,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-4,0,-1,-6,-14,-21,-26,-26,-21,-14,-6,-1,0,-4,-12,-20,-25,-26,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-4,0,-1,-6,-14,-21,-26,-26,-21,-14,-6,-1,0,-4,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-4,0,-1,-6,-14,-21,-26,-26,-22,-14,-6,-1,0,-4,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-5,0,-1,-6,-14,-21,-26,-26,-22,-14,-6,-1,0,-4,-11,-19,-25,-27,-23,-16,-8,-2,0,-3,-9,-17,-24,-27,-25,-18,-10,-3,0,-2,-7,-15,-23,-27,-26,-20,-12,-5,0,-1,-6,-13,-21,-26,-26,-22,-14,-6,-1,0,-4,-11,-19,-25,-27,-23,-16,-8,-2,0,-3,-9,-17,-24,-27,-25,-18,-10,-3,0,-1,-7,-15,-23,-26,-26,-20,-12,-5,0,-1,-6,-13,-21,-26,-26,-22,-14,-7,-1,0,-4,-11,-19,-25,-27,-23,-17,-8,-2,0,-3,-9,-17,-24,-27,-25,-18,-10,-3,0,-1,-7,-15,-22,-26,-26,-20,-13,-5,0,-1,-5,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-23,-17,-9,-2,0,-2,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-20,-13,-5,0,-1,-5,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-2,0,-2,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-5,-1,-1,-5,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-2,0,-2,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-5,-1,-1,-5,-13,-20,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-2,0,-2,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-5,-1,0,-5,-13,-20,-26,-26,-22,-15,-7,-1,0,-3,-10,-19,-25,-27,-24,-17,-9,-3,0,-2,-8,-17,-23,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-6,-1,0,-5,-12,-20,-26,-26,-23,-15,-7,-2,0,-3,-10,-18,-25,-27,-24,-17,-9,-3,0,-2,-8,-16,-23,-27,-25,-19,-11,-4,0,-1,-7,-14,-22,-26,-26,-21,-13,-6,-1,0,-5,-12,-20,-26,-27,-23,-15,-7,-2,0,-3,-10,-18,-25,-27,-24,-17,-9,-3,0,-2,-8,-16,-23,-27,-25,-19,-11,-4,0,-1,-6,-14,-22,-26,-26,-21,-14,-6,-1,0,-5,-12,-20,-26,-27,-23,-16,-8,-2,0,-3,-10,-18,-25,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-4,0,-1,-6,-14,-22,-26,-26,-21,-14,-6,-1,0,-5,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-4,0,-1,-6,-14,-22,-26,-26,-21,-14,-6,-1,0,-4,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-4,0,-1,-6,-14,-21,-26,-26,-22,-14,-6,-1,0,-4,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-5,0,-1,-6,-14,-21,-26,-26,-22,-14,-6,-1,0,-4,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-5,0,-1,-6,-14,-21,-26,-26,-22,-14,-6,-1,0,-4,-12,-19,-25,-27,-23,-16,-8,-2,0,-3,-9,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-5,0,-1,-6,-13,-21,-26,-26,-22,-14,-6,-1,0,-4,-11,-19,-25,-27,-23,-16,-8,-2,0,-3,-9,-17,-24,-27,-25,-18,-10,-3,0,-2,-7,-15,-23,-26,-26,-20,-12,-5,0,-1,-6,-13,-21,-26,-26,-22,-14,-7,-1,0,-4,-11,-19,-25,-27,-23,-16,-8,-2,0,-3,-9,-17,-24,-27,-25,-18,-10,-3,0,-2,-7,-15,-23,-26,-26,-20,-12,-5,0,-1,-6,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-23,-17,-8,-2,0,-3,-9,-17,-24,-27,-25,-19,-10,-3,0,-1,-7,-15,-23,-26,-26,-20,-13,-5,0,-1,-5,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-2,0,-3,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-5,-1,-1,-5,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-2,0,-2,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-5,-1,-1,-5,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-2,0,-2,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-5,-1,-1,-5,-13,-21,-26,-27,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-3,0,-2,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-5,-1,-1,-5,-13,-20,-26,-27,-23,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-3,0,-2,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-6,-1,0,-5,-13,-20,-26,-27,-23,-15,-7,-2,0,-3,-10,-18,-25,-27,-24,-17,-9,-3,0,-2,-8,-17,-23,-27,-25,-19,-11,-4,0,-1,-7,-14,-22,-26,-26,-21,-13,-6,-1,0,-5,-12,-20,-26,-27,-23,-15,-7,-2,0,-3,-10,-18,-25,-27,-24,-17,-9,-3,0,-2,-8,-16,-23,-27,-25,-19,-11,-4,0,-1,-6,-14,-22,-26,-26,-21,-13,-6,-1,0,-5,-12,-20,-26,-27,-23,-15,-7,-2,0,-3,-10,-18,-25,-27,-24,-18,-9,-3,0,-2,-8,-16,-23,-27,-25,-19,-11,-4,0,-1,-6,-14,-22,-26,-26,-21,-14,-6,-1,0,-5,-12,-20,-26,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-4,0,-1,-6,-14,-22,-26,-26,-21,-14,-6,-1,0,-5,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-4,0,-1,-6,-14,-22,-26,-26,-21,-14,-6,-1,0,-5,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-4,0,-1,-6,-14,-22,-26,-26,-21,-14,-6,-1,0,-4,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-5,0,-1,-6,-14,-21,-26,-26,-22,-14,-6,-1,0,-4,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-26,-20,-12,-5,0,-1,-6,-14,-21,-26,-26,-22,-14,-6,-1,0,-4,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-25,-18,-10,-3,0,-2,-8,-16,-23,-27,-26,-20,-12,-5,0,-1,-6,-14,-21,-26,-26,-22,-14,-6,-1,0,-4,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-9,-18,-24,-27,-25,-18,-10,-3,0,-2,-8,-16,-23,-27,-26,-20,-12,-5,0,-1,-6,-13,-21,-26,-26,-22,-14,-7,-1,0,-4,-11,-19,-25,-27,-23,-16,-8,-2,0,-3,-9,-17,-24,-27,-25,-18,-10,-3,0,-2,-7,-15,-23,-27,-26,-20,-12,-5,0,-1,-6,-13,-21,-26,-26,-22,-14,-7,-1,0,-4,-11,-19,-25,-27,-23,-17,-8,-2,0,-3,-9,-17,-24,-27,-25,-19,-10,-3,0,-2,-7,-15,-23,-27,-26,-20,-13,-5,-1,-1,-6,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-2,0,-3,-9,-17,-24,-27,-25,-19,-11,-4,0,-2,-7,-15,-22,-26,-26,-20,-13,-5,-1,-1,-5,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-2,0,-3,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-5,-1,-1,-5,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-2,0,-2,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-5,-1,-1,-5,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-2,0,-2,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-5,-1,-1,-5,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-2,0,-2,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-5,-1,-1,-5,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-3,0,-2,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-5,-1,-1,-5,-13,-20,-26,-27,-23,-15,-7,-2,0,-4,-11,-19,-25,-27,-24,-17,-9,-3,0,-2,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-6,-1,-1,-5,-13,-20,-26,-27,-23,-15,-7,-2,0,-3,-10,-19,-25,-27,-24,-17,-9,-3,0,-2,-8,-17,-23,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-6,-1,0,-5,-12,-20,-26,-27,-23,-15,-7,-2,0,-3,-10,-18,-25,-27,-24,-18,-9,-3,0,-2,-8,-16,-23,-27,-25,-19,-11,-4,0,-1,-6,-14,-22,-26,-26,-21,-14,-6,-1,0,-5,-12,-20,-26,-27,-23,-16,-8,-2,0,-3,-10,-18,-25,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-4,0,-1,-6,-14,-22,-26,-26,-21,-14,-6,-1,0,-5,-12,-20,-26,-27,-23,-16,-8,-2,0,-3,-10,-18,-25,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-4,0,-1,-6,-14,-22,-26,-26,-21,-14,-6,-1,0,-5,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-4,0,-1,-6,-14,-22,-26,-26,-21,-14,-6,-1,0,-5,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-4,0,-1,-6,-14,-21,-26,-26,-22,-14,-6,-1,0,-4,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-5,0,-1,-6,-14,-21,-26,-26,-22,-14,-6,-1,0,-4,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-5,0,-1,-6,-14,-21,-26,-26,-22,-14,-6,-1,0,-4,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-26,-20,-12,-5,0,-1,-6,-14,-21,-26,-26,-22,-14,-6,-1,0,-4,-12,-19,-25,-27,-23,-16,-8,-2,0,-3,-9,-18,-24,-27,-25,-18,-10,-3,0,-2,-8,-16,-23,-27,-26,-20,-12,-5,0,-1,-6,-14,-21,-26,-26,-22,-14,-6,-1,0,-4,-11,-19,-25,-27,-23,-16,-8,-2,0,-3,-9,-17,-24,-27,-25,-18,-10,-3,0,-2,-7,-15,-23,-27,-26,-20,-12,-5,0,-1,-6,-13,-21,-26,-26,-22,-14,-7,-1,0,-4,-11,-19,-25,-27,-23,-16,-8,-2,0,-3,-9,-17,-24,-27,-25,-18,-10,-3,0,-2,-7,-15,-23,-27,-26,-20,-12,-5,-1,-1,-6,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-2,0,-3,-9,-17,-24,-27,-25,-19,-11,-4,0,-2,-7,-15,-23,-27,-26,-20,-13,-5,-1,-1,-6,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-2,0,-3,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-23,-27,-26,-21,-13,-5,-1,-1,-5,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-2,0,-2,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-5,-1,-1,-5,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-2,0,-2,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-5,-1,-1,-5,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-2,0,-2,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-5,-1,-1,-5,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-3,0,-2,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-5,-1,-1,-5,-13,-20,-26,-26,-22,-15,-7,-2,0,-4,-11,-19,-25,-27,-24,-17,-9,-3,0,-2,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-6,-1,-1,-5,-13,-20,-26,-26,-23,-15,-7,-2,0,-3,-10,-19,-25,-27,-24,-17,-9,-3,0,-2,-8,-17,-23,-27,-25,-19,-11,-4,0,-1,-7,-14,-22,-26,-26,-21,-13,-6,-1,0,-5,-12,-20,-26,-27,-23,-15,-7,-2,0,-3,-10,-18,-25,-27,-24,-17,-9,-3,0,-2,-8,-16,-23,-27,-25,-19,-11,-4,0,-1,-7,-14,-22,-26,-26,-21,-13,-6,-1,0,-5,-12,-20,-26,-27,-23,-15,-7,-2,0,-3,-10,-18,-25,-27,-24,-18,-9,-3,0,-2,-8,-16,-23,-27,-25,-19,-11,-4,0,-1,-6,-14,-22,-26,-26,-21,-14,-6,-1,0,-5,-12,-20,-26,-27,-23,-16,-8,-2,0,-3,-10,-18,-25,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-4,0,-1,-6,-14,-22,-26,-26,-21,-14,-6,-1,0,-5,-12,-20,-26,-27,-23,-16,-8,-2,0,-3,-10,-18,-25,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-4,0,-1,-6,-14,-22,-26,-26,-21,-14,-6,-1,0,-5,-12,-20,-26,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-4,0,-1,-6,-14,-22,-26,-26,-22,-14,-6,-1,0,-5,-12,-20,-26,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-26,-20,-12,-5,0,-1,-6,-14,-22,-26,-26,-22,-14,-6,-1,0,-4,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-26,-20,-12,-5,0,-1,-6,-14,-21,-26,-26,-22,-14,-6,-1,0,-4,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-25,-18,-10,-3,0,-2,-8,-16,-23,-27,-26,-20,-12,-5,0,-1,-6,-14,-21,-26,-26,-22,-14,-6,-1,0,-4,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-25,-18,-10,-3,0,-2,-8,-16,-23,-27,-26,-20,-12,-5,0,-1,-6,-14,-21,-26,-26,-22,-14,-6,-1,0,-4,-11,-19,-25,-27,-23,-16,-8,-2,0,-3,-9,-18,-24,-27,-25,-18,-10,-3,0,-2,-7,-15,-23,-27,-26,-20,-12,-5,0,-1,-6,-13,-21,-26,-26,-22,-14,-7,-1,0,-4,-11,-19,-25,-27,-23,-16,-8,-2,0,-3,-9,-17,-24,-27,-25,-18,-10,-3,0,-2,-7,-15,-23,-27,-26,-20,-12,-5,0,-1,-6,-13,-21,-26,-26,-22,-14,-7,-1,0,-4,-11,-19,-25,-27,-23,-17,-8,-2,0,-3,-9,-17,-24,-27,-25,-19,-10,-3,0,-2,-7,-15,-23,-26,-26,-20,-13,-5,-1,-1,-6,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-2,0,-3,-9,-17,-24,-27,-25,-19,-11,-4,0,-2,-7,-15,-22,-26,-26,-20,-13,-5,-1,-1,-5,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-2,0,-3,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-5,-1,-1,-5,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-2,0,-2,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-5,-1,-1,-5,-13,-21,-26,-27,-23,-15,-7,-2,0,-3,-10,-18,-24,-26,-23,-16,-9,-2,0,-2,-9,-16,-23,-26,-24,-18,-10,-3,0,-2,-7,-15,-23,-27,-26,-21,-13,-5,-1,-1,-5,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-2,0,-2,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-5,-1,-1,-5,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-3,0,-2,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-5,-1,-1,-5,-13,-20,-26,-26,-22,-15,-7,-2,0,-4,-11,-19,-25,-27,-24,-17,-9,-3,0,-2,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-6,-1,-1,-5,-13,-20,-26,-26,-23,-15,-7,-2,0,-3,-10,-19,-25,-27,-24,-17,-9,-3,0,-2,-8,-17,-23,-27,-25,-19,-11,-4,0,-1,-7,-14,-22,-26,-26,-21,-13,-6,-1,0,-5,-12,-20,-26,-27,-23,-15,-7,-2,0,-3,-10,-18,-25,-27,-24,-17,-9,-3,0,-2,-8,-16,-23,-27,-25,-19,-11,-4,0,-1,-7,-14,-22,-26,-26,-21,-13,-6,-1,0,-5,-12,-20,-26,-27,-23,-15,-7,-2,0,-3,-10,-18,-25,-27,-24,-18,-9,-3,0,-2,-8,-16,-23,-27,-25,-19,-11,-4,0,-1,-6,-14,-22,-26,-26,-21,-14,-6,-1,0,-5,-12,-20,-26,-27,-23,-16,-8,-2,0,-3,-10,-18,-25,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-4,0,-1,-6,-14,-22,-26,-26,-21,-14,-6,-1,0,-5,-12,-20,-26,-27,-23,-16,-8,-2,0,-3,-10,-18,-25,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-4,0,-1,-6,-14,-22,-26,-26,-21,-14,-6,-1,0,-5,-12,-20,-26,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-4,0,-1,-6,-14,-22,-26,-26,-22,-14,-6,-1,0,-5,-12,-20,-26,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-26,-20,-12,-5,0,-1,-6,-14,-22,-26,-26,-22,-14,-6,-1,0,-4,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-26,-20,-12,-5,0,-1,-6,-14,-21,-26,-26,-22,-14,-6,-1,0,-4,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-25,-18,-10,-3,0,-2,-8,-16,-23,-27,-26,-20,-12,-5,0,-1,-6,-14,-21,-26,-26,-22,-14,-6,-1,0,-4,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-25,-18,-10,-3,0,-2,-8,-16,-23,-27,-26,-20,-12,-5,0,-1,-6,-14,-21,-26,-26,-22,-14,-6,-1,0,-4,-11,-19,-25,-27,-23,-16,-8,-2,0,-3,-9,-18,-24,-27,-25,-18,-10,-3,0,-2,-7,-15,-23,-27,-26,-20,-12,-5,0,-1,-6,-13,-21,-26,-26,-22,-14,-7,-1,0,-4,-11,-19,-25,-27,-23,-16,-8,-2,0,-3,-9,-17,-24,-27,-25,-18,-10,-3,0,-2,-7,-15,-23,-27,-26,-20,-12,-5,0,-1,-6,-13,-21,-26,-26,-22,-14,-7,-1,0,-4,-11,-19,-25,-27,-23,-17,-8,-2,0,-3,-9,-17,-24,-27,-25,-19,-10,-3,0,-2,-7,-15,-23,-26,-26,-20,-13,-5,-1,-1,-6,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-2,0,-3,-9,-17,-24,-27,-25,-19,-11,-4,0,-2,-7,-15,-22,-26,-26,-20,-13,-5,-1,-1,-5,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-2,0,-3,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-5,-1,-1,-5,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-2,0,-2,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-5,-1,-1,-5,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-2,0,-2,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-5,-1,-1,-5,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-2,0,-2,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-5,-1,-1,-5,-13,-21,-26,-27,-23,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-3,0,-2,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-6,-1,-1,-5,-13,-20,-26,-27,-23,-15,-7,-2,0,-4,-11,-19,-25,-27,-24,-17,-9,-3,0,-2,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-6,-1,-1,-5,-12,-20,-26,-27,-23,-15,-7,-2,0,-3,-10,-18,-25,-27,-24,-17,-9,-3,0,-2,-8,-16,-23,-27,-25,-19,-11,-4,0,-1,-7,-14,-22,-26,-26,-21,-13,-6,-1,0,-5,-12,-20,-26,-27,-23,-15,-7,-2,0,-3,-10,-18,-25,-27,-24,-17,-9,-3,0,-2,-8,-16,-23,-27,-25,-19,-11,-4,0,-1,-6,-14,-22,-26,-26,-21,-14,-6,-1,0,-5,-12,-20,-26,-27,-23,-16,-8,-2,0,-3,-10,-18,-25,-27,-24,-18,-9,-3,0,-2,-8,-16,-23,-27,-25,-19,-12,-4,0,-1,-6,-14,-22,-26,-26,-21,-14,-6,-1,0,-5,-12,-20,-26,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-4,0,-1,-6,-14,-22,-26,-26,-21,-14,-6,-1,0,-5,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-4,0,-1,-6,-14,-22,-26,-26,-21,-14,-6,-1,0,-5,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-4,0,-1,-6,-14,-22,-26,-26,-21,-14,-6,-1,0,-4,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-5,0,-1,-6,-14,-21,-26,-26,-22,-14,-6,-1,0,-4,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-5,0,-1,-6,-14,-21,-26,-26,-22,-14,-6,-1,0,-4,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-25,-18,-10,-3,0,-2,-8,-16,-23,-27,-26,-20,-12,-5,0,-1,-6,-14,-21,-26,-26,-22,-14,-6,-1,0,-4,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-25,-18,-10,-3,0,-2,-8,-16,-23,-27,-26,-20,-12,-5,0,-1,-6,-14,-21,-26,-26,-22,-14,-6,-1,0,-4,-11,-19,-25,-27,-23,-16,-8,-2,0,-3,-9,-18,-24,-27,-25,-18,-10,-3,0,-2,-7,-15,-23,-27,-26,-20,-12,-5,0,-1,-6,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-23,-17,-8,-2,0,-3,-9,-17,-24,-27,-25,-19,-10,-3,0,-2,-7,-15,-23,-27,-26,-20,-13,-5,-1,-1,-6,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-2,0,-3,-9,-17,-24,-27,-25,-19,-11,-4,0,-2,-7,-15,-23,-27,-26,-20,-13,-5,-1,-1,-5,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-2,0,-3,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-5,-1,-1,-5,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-2,0,-2,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-5,-1,-1,-5,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-2,0,-2,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-5,-1,-1,-5,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-2,0,-2,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-5,-1,-1,-5,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-3,0,-2,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-5,-1,-1,-5,-13,-20,-26,-26,-22,-15,-7,-2,0,-4,-11,-19,-25,-27,-24,-17,-9,-3,0,-2,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-6,-1,-1,-5,-13,-20,-26,-27,-23,-15,-7,-2,0,-3,-10,-19,-25,-27,-24,-17,-9,-3,0,-2,-8,-17,-23,-27,-25,-19,-11,-4,0,-1,-7,-14,-22,-26,-26,-21,-13,-6,-1,0,-5,-12,-20,-26,-27,-23,-15,-7,-2,0,-3,-10,-18,-25,-27,-24,-17,-9,-3,0,-2,-8,-16,-23,-27,-25,-19,-11,-4,0,-1,-7,-14,-22,-26,-26,-21,-13,-6,-1,0,-5,-12,-20,-26,-27,-23,-16,-8,-2,0,-3,-10,-18,-25,-27,-24,-18,-9,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-4,0,-1,-6,-14,-22,-26,-26,-21,-14,-6,-1,0,-5,-12,-20,-26,-27,-23,-16,-8,-2,0,-3,-10,-18,-25,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-4,0,-1,-6,-14,-22,-26,-26,-21,-14,-6,-1,0,-5,-12,-20,-26,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-4,0,-1,-6,-14,-22,-26,-26,-21,-14,-6,-1,0,-5,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-4,0,-1,-6,-14,-21,-26,-26,-22,-14,-6,-1,0,-4,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-5,0,-1,-6,-14,-21,-26,-26,-22,-14,-6,-1,0,-4,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-5,0,-1,-6,-14,-21,-26,-26,-22,-14,-6,-1,0,-4,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-26,-20,-12,-5,0,-1,-6,-14,-21,-26,-26,-22,-14,-6,-1,0,-4,-11,-19,-25,-27,-23,-16,-8,-2,0,-3,-9,-18,-24,-27,-25,-18,-10,-3,0,-2,-7,-15,-23,-27,-26,-20,-12,-5,0,-1,-6,-13,-21,-26,-26,-22,-14,-6,-1,0,-4,-11,-19,-25,-27,-23,-16,-8,-2,0,-3,-9,-17,-24,-27,-25,-18,-10,-3,0,-2,-7,-15,-23,-27,-26,-20,-12,-5,0,-1,-6,-13,-21,-26,-26,-22,-14,-7,-1,0,-4,-11,-19,-25,-27,-23,-17,-8,-2,0,-3,-9,-17,-24,-27,-25,-18,-10,-3,0,-2,-7,-15,-23,-27,-26,-20,-13,-5,0,-1,-6,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-2,0,-3,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-23,-27,-26,-20,-13,-5,-1,-1,-5,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-2,0,-3,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-27,-26,-21,-13,-5,-1,-1,-5,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-2,0,-2,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-5,-1,-1,-5,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-2,0,-2,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-5,-1,-1,-5,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-3,0,-2,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-5,-1,0,-5,-13,-20,-26,-26,-23,-15,-7,-1,0,-3,-10,-19,-25,-27,-24,-17,-9,-3,0,-2,-8,-17,-23,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-6,-1,0,-5,-12,-20,-26,-26,-23,-15,-7,-2,0,-3,-10,-18,-25,-27,-24,-17,-9,-3,0,-2,-8,-16,-23,-27,-25,-19,-11,-4,0,-1,-7,-14,-22,-26,-26,-21,-13,-6,-1,0,-5,-12,-20,-26,-26,-23,-15,-7,-2,0,-3,-10,-18,-25,-27,-24,-17,-9,-3,0,-2,-8,-16,-23,-27,-25,-19,-11,-4,0,-1,-6,-14,-22,-26,-26,-21,-13,-6,-1,0,-5,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-9,-3,0,-2,-8,-16,-23,-27,-25,-19,-12,-4,0,-1,-6,-14,-22,-26,-26,-21,-14,-6,-1,0,-5,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-4,0,-1,-6,-14,-22,-26,-26,-21,-14,-6,-1,0,-5,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-4,0,-1,-6,-14,-22,-26,-26,-21,-14,-6,-1,0,-4,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-4,0,-1,-6,-14,-21,-26,-26,-22,-14,-6,-1,0,-4,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-5,0,-1,-6,-14,-21,-26,-26,-22,-14,-6,-1,0,-4,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-25,-18,-10,-3,0,-2,-8,-16,-23,-27,-26,-20,-12,-5,0,-1,-6,-14,-21,-26,-26,-22,-14,-6,-1,0,-4,-11,-19,-25,-27,-23,-16,-8,-2,0,-3,-9,-17,-24,-27,-25,-18,-10,-3,0,-2,-7,-15,-23,-27,-26,-20,-12,-5,0,-1,-6,-13,-21,-26,-26,-22,-14,-7,-1,0,-4,-11,-19,-25,-27,-23,-16,-8,-2,0,-3,-9,-17,-24,-27,-25,-18,-10,-3,0,-2,-7,-15,-23,-26,-26,-20,-12,-5,0,-1,-6,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-23,-17,-8,-2,0,-3,-9,-17,-24,-27,-25,-19,-10,-3,0,-1,-7,-15,-22,-26,-26,-20,-13,-5,0,-1,-5,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-2,0,-2,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-20,-13,-5,-1,-1,-5,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-2,0,-2,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-5,-1,-1,-5,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-2,0,-2,-9,-17,-24,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-5,-1,0,-5,-13,-20,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-24,-17,-9,-2,0,-2,-9,-17,-23,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-5,-1,0,-5,-13,-20,-26,-26,-22,-15,-7,-1,0,-3,-10,-18,-25,-27,-24,-17,-9,-3,0,-2,-8,-17,-23,-27,-25,-19,-11,-4,0,-1,-7,-14,-22,-26,-26,-21,-13,-6,-1,0,-5,-12,-20,-26,-26,-23,-15,-7,-1,0,-3,-10,-18,-25,-27,-24,-17,-9,-3,0,-2,-8,-16,-23,-27,-25,-19,-11,-4,0,-1,-6,-14,-22,-26,-26,-21,-13,-6,-1,0,-5,-12,-20,-26,-27,-23,-15,-7,-2,0,-3,-10,-18,-25,-27,-24,-17,-9,-3,0,-2,-8,-16,-23,-27,-25,-19,-11,-4,0,-1,-6,-14,-22,-26,-26,-21,-14,-6,-1,0,-5,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-4,0,-1,-6,-14,-22,-26,-26,-21,-14,-6,-1,0,-4,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-4,0,-1,-6,-14,-21,-26,-26,-21,-14,-6,-1,0,-4,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-26,-25,-20,-12,-4,0,-1,-6,-14,-21,-26,-26,-21,-14,-6,-1,0,-4,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-26,-25,-20,-12,-5,0,-1,-6,-14,-21,-26,-26,-22,-14,-6,-1,0,-4,-11,-19,-25,-27,-23,-16,-8,-2,0,-3,-9,-17,-24,-27,-24,-18,-10,-3,0,-2,-7,-15,-23,-26,-25,-20,-12,-5,0,-1,-6,-13,-21,-26,-26,-22,-14,-6,-1,0,-4,-11,-19,-25,-27,-23,-16,-8,-2,0,-3,-9,-17,-24,-27,-24,-18,-10,-3,0,-2,-7,-15,-23,-26,-25,-20,-12,-5,0,-1,-6,-13,-21,-26,-26,-22,-14,-6,-1,0,-4,-11,-19,-25,-27,-23,-16,-8,-2,0,-3,-9,-17,-24,-27,-24,-18,-10,-3,0,-1,-7,-15,-22,-26,-25,-20,-12,-5,0,-1,-5,-13,-21,-26,-26,-22,-14,-6,-1,0,-4,-11,-19,-25,-27,-23,-16,-8,-2,0,-3,-9,-17,-24,-27,-25,-18,-10,-3,0,-1,-7,-15,-22,-26,-26,-20,-12,-5,0,-1,-5,-13,-21,-26,-26,-22,-14,-7,-1,0,-4,-11,-19,-25,-27,-23,-16,-8,-2,0,-2,-9,-17,-24,-27,-25,-18,-10,-3,0,-1,-7,-15,-22,-26,-26,-20,-12,-5,0,-1,-5,-13,-21,-26,-26,-22,-14,-7,-1,0,-4,-11,-19,-25,-27,-23,-17,-8,-2,0,-2,-9,-17,-24,-27,-25,-18,-10,-3,0,-1,-7,-15,-22,-26,-26,-20,-12,-5,0,-1,-5,-13,-21,-26,-26,-22,-14,-7,-1,0,-4,-11,-19,-25,-27,-23,-17,-8,-2,0,-3,-9,-17,-24,-27,-25,-18,-10,-3,0,-1,-7,-15,-23,-26,-26,-20,-12,-5,0,-1,-6,-13,-21,-26,-26,-22,-14,-7,-1,0,-4,-11,-19,-25,-27,-23,-16,-8,-2,0,-3,-9,-17,-24,-27,-25,-18,-10,-3,0,-2,-7,-15,-23,-27,-26,-20,-12,-5,0,-1,-6,-13,-21,-26,-26,-22,-14,-6,-1,0,-4,-12,-19,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-12,-4,0,-1,-6,-14,-22,-26,-26,-21,-14,-6,-1,0,-5,-12,-20,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-25,-27,-24,-17,-9,-3,0,-2,-8,-17,-23,-27,-25,-19,-11,-4,0,-1,-7,-15,-22,-26,-26,-21,-13,-5,-1,-1,-5,-13,-21,-26,-26,-22,-15,-7,-1,0,-4,-11,-19,-25,-27,-23,-16,-8,-2,0,-3,-10,-18,-24,-27,-24,-18,-10,-3,0,-2,-8,-16,-23,-27,-25,-20,-11,-4,0,-1,-6,-14,-22,-26,-26,-21,-13,-5,0,0,-5,-13,-21,-26,-26,-22,-14,-6,-1,0,-4,-11,-19,-25,-26,-23,-15,-7,-1,0,-3,-10,-18,-24,-26,-23,-17,-8,-2,1,-2,-8,-16,-23,-26,-24,-17,-9,-2,1,-1,-7,-15,-22,-25,-24,-18,-10,-2,1,0,-6,-14,-21,-25,-24,-18,-10,-2,2,1,-4,-12,-20,-24,-23,-17,-9,-1,3,2,-3,-11,-18,-22,-22,-16,-8,0,4,4,-1,-9,-17,-21,-20,-14,-6,2,7,6,1,-7,-15,-19,-17,-11,-2,5,10,8,3,-6,-12,-15,-13,-6,3,11,14,11,5,-3,-9,-10,-6,2,12,18,19,14,6,-1,-5,-3,4,14,22,25,21,14,5,0,1,8,17,25,26,19,8,-2,-6,-2,5,10,6,-9,-25,-23,14,86,154,123,-157,-867,-2165,-4114,-6597,-9250,-11441,-12321,-10951,-6496,1531,13045,27230,42504,56644,67075,71288,67313,54163,32144,2968,-30393,-64073,-93866,-115857,-127009,-125625,-111575,-86282,-52476,-13777,25801,62345,92450,113507,123853,122817,110673,88565,58398,22725,-15401,-52620,-85508,-110893,-126181,-129685,-120865,-100452,-70408,-33720,5942,44658,78693,104893,120974,125679,118817,101200,74509,41126,3952,-33799,-68808,-97894,-118286,-127897,-125582,-111324,-86315,-52888,-14297,25635,62949,94001,115856,126583,125395,112656,89765,58951,23041,-14792,-51264,-83205,-107773,-122679,-126394,-118339,-99014,-70035,-34045,5518,44768,79802,107150,124164,129304,122266,103951,76305,42053,4401,-33271,-67676,-95854,-115361,-124440,-122158,-108523,-84555,-52266,-14552,25042,62665,94571,117555,129323,128764,116058,92613,60865,23963,-14585,-51266,-82858,-106666,-120691,-123739,-115499,-96574,-68486,-33611,4960,43657,78757,106769,124832]
    coef_imag = [0,-39494,-75073,-103266,-121426,-127984,-122552,-105891,-79753,-46652,-9605,28125,63268,92769,113999,124955,124459,112312,89402,57695,20111,-19741,-57934,-90664,-114686,-127685,-128520,-117302,-95329,-64877,-28912,9227,46134,78604,103852,119691,124680,118245,100770,73629,39147,446,-38812,-74789,-103890,-123177,-130724,-125834,-109111,-82345,-48275,-10250,28142,63422,92513,112951,123040,121932,109682,87253,56490,20028,-18876,-56601,-89496,-114268,-128363,-130288,-119810,-97993,-67074,-30180,9040,46831,79713,104795,119984,124103,116916,99106,72206,38495,868,-37357,-72677,-101717,-121567,-130121,-126363,-110529,-84129,-49793,-10967,28487,64744,94416,114881,124478,122579,109558,86683,55975,20051,-18032,-54969,-87414,-112253,-126911,-129678,-119995,-98640,-67751,-30650,8537,45407,75896,96853,106481,104558,92399,72564,48379,23368,695,-17278,-29233,-34948,-35137,-31163,-24685,-17323,-10392,-4760,-814,1466,2383,2374,1875,1235,675,291,85,7,-4,4,4,-6,-19,-26,-24,-14,-2,5,5,-2,-10,-14,-12,-4,6,15,18,16,8,0,-4,-3,4,13,21,25,23,16,7,1,-1,3,11,20,26,26,22,14,6,1,1,6,14,22,26,25,19,11,3,-1,1,7,15,22,25,24,17,9,1,-2,0,6,14,21,24,22,16,7,0,-3,-2,5,13,20,23,21,14,6,-1,-5,-3,3,11,18,21,19,13,5,-2,-6,-5,1,9,17,20,19,13,4,-3,-7,-6,0,7,15,19,18,12,4,-3,-8,-7,-2,5,13,18,17,12,4,-3,-8,-9,-4,3,11,16,17,13,5,-3,-9,-10,-6,1,9,15,16,13,6,-3,-9,-11,-7,-1,7,14,16,13,6,-2,-9,-11,-9,-3,5,12,15,13,7,-1,-8,-12,-10,-5,3,11,15,14,8,0,-7,-12,-11,-6,1,9,14,14,9,2,-6,-12,-12,-8,-1,7,13,14,10,3,-5,-11,-13,-10,-3,5,12,14,11,4,-4,-10,-13,-11,-5,3,10,13,12,6,-2,-10,-13,-12,-7,1,9,13,12,7,-1,-8,-13,-13,-8,-1,7,12,13,8,1,-7,-13,-14,-10,-3,5,11,13,9,3,-6,-12,-14,-11,-5,3,10,13,10,4,-4,-11,-14,-13,-7,1,8,12,11,6,-2,-10,-14,-14,-9,-1,7,12,12,7,0,-8,-14,-14,-10,-3,5,11,12,9,1,-7,-13,-15,-12,-5,3,10,12,10,3,-5,-12,-15,-13,-7,1,8,12,11,5,-3,-10,-15,-14,-9,-1,7,11,11,7,-1,-9,-14,-15,-10,-3,5,10,12,8,1,-7,-13,-15,-12,-5,3,9,12,9,3,-5,-12,-15,-13,-7,1,8,12,10,5,-3,-11,-15,-14,-9,-1,6,11,11,6,-1,-9,-14,-15,-11,-3,5,10,11,8,1,-7,-13,-15,-12,-5,3,9,12,9,3,-6,-12,-15,-13,-7,1,8,11,10,4,-4,-11,-15,-14,-9,-1,6,11,11,6,-2,-9,-14,-15,-11,-3,5,10,11,8,0,-8,-14,-15,-12,-5,3,9,11,9,2,-6,-12,-15,-13,-7,1,8,11,10,4,-4,-11,-15,-14,-9,-1,6,11,11,6,-2,-9,-14,-15,-11,-3,5,10,11,8,0,-8,-14,-15,-12,-5,3,9,11,9,2,-6,-12,-15,-13,-7,1,8,11,10,4,-4,-11,-15,-14,-9,-1,6,11,11,6,-2,-9,-14,-15,-11,-3,4,10,11,8,0,-8,-14,-15,-12,-5,3,9,11,9,2,-6,-12,-15,-13,-7,1,8,11,10,4,-4,-11,-15,-14,-9,-1,6,11,11,6,-2,-9,-14,-15,-11,-4,4,10,11,8,1,-7,-14,-15,-12,-6,2,9,11,9,3,-6,-12,-15,-14,-8,0,8,11,10,4,-3,-11,-15,-14,-9,-2,6,11,11,6,-1,-9,-14,-15,-11,-4,4,10,11,8,1,-7,-13,-15,-12,-6,2,9,11,9,3,-5,-12,-15,-14,-8,0,8,11,10,5,-3,-11,-15,-14,-9,-2,6,11,11,6,-1,-9,-14,-15,-11,-4,4,10,11,8,1,-7,-13,-15,-12,-6,2,9,11,9,3,-5,-12,-15,-14,-8,0,7,11,10,5,-3,-11,-15,-14,-9,-2,6,11,11,6,-1,-9,-14,-15,-11,-4,4,10,11,8,1,-7,-13,-15,-12,-6,2,9,11,9,3,-5,-12,-15,-14,-8,0,7,11,10,5,-3,-10,-15,-14,-10,-2,6,11,11,7,-1,-9,-14,-15,-11,-4,4,10,11,8,1,-7,-13,-15,-13,-6,2,9,12,9,3,-5,-12,-15,-14,-8,0,7,11,10,5,-3,-10,-15,-15,-10,-2,6,11,11,7,-1,-9,-14,-15,-11,-4,4,10,11,8,1,-7,-13,-15,-13,-6,2,9,12,10,3,-5,-12,-15,-14,-8,0,7,11,11,5,-3,-10,-15,-15,-10,-2,6,11,11,7,-1,-8,-14,-15,-11,-4,4,10,12,8,2,-7,-13,-15,-13,-6,2,9,12,10,4,-4,-12,-15,-14,-8,0,7,11,11,5,-2,-10,-15,-15,-10,-2,6,11,11,7,0,-8,-14,-15,-11,-4,4,10,12,9,2,-6,-13,-15,-13,-6,2,9,12,10,4,-4,-11,-15,-14,-8,0,7,11,11,6,-2,-10,-14,-14,-10,-2,6,11,11,7,0,-8,-14,-15,-11,-4,4,10,12,9,2,-6,-13,-15,-13,-6,2,9,12,10,4,-4,-11,-15,-14,-8,0,7,11,11,6,-2,-10,-14,-14,-10,-2,6,11,11,7,0,-8,-14,-15,-11,-4,4,10,12,9,2,-6,-12,-15,-13,-6,2,9,12,10,4,-4,-11,-15,-14,-8,0,7,11,11,6,-2,-9,-14,-14,-10,-2,5,11,12,8,0,-8,-13,-15,-11,-4,4,10,12,9,2,-6,-12,-15,-13,-6,2,9,12,10,4,-4,-11,-15,-14,-8,0,7,11,11,6,-2,-9,-14,-14,-10,-2,5,11,12,8,0,-7,-13,-15,-11,-5,4,10,12,9,3,-6,-12,-15,-13,-7,2,8,12,10,4,-4,-11,-15,-14,-8,-1,7,11,11,6,-1,-9,-14,-14,-10,-3,5,11,12,8,1,-7,-13,-15,-12,-5,3,10,12,9,3,-5,-12,-15,-13,-7,1,8,12,10,5,-3,-11,-15,-14,-8,-1,7,11,11,6,-1,-9,-14,-14,-10,-3,5,11,12,8,1,-7,-13,-15,-12,-5,3,10,12,9,3,-5,-12,-15,-13,-7,1,8,12,10,5,-3,-11,-15,-14,-9,-1,7,11,11,7,-1,-9,-14,-14,-10,-3,5,11,12,8,1,-7,-13,-15,-12,-5,3,10,12,9,3,-5,-12,-15,-13,-7,1,8,12,11,5,-3,-10,-14,-14,-9,-1,7,11,11,7,-1,-9,-14,-14,-10,-3,5,11,12,8,1,-7,-13,-15,-12,-5,3,10,12,10,3,-5,-12,-15,-13,-7,1,8,12,11,5,-3,-10,-14,-14,-9,-1,7,11,11,7,-1,-9,-14,-14,-10,-3,5,11,12,8,1,-7,-13,-15,-12,-5,3,10,12,10,3,-5,-12,-15,-13,-7,1,8,12,11,5,-3,-10,-14,-14,-9,-1,7,11,12,7,-1,-8,-14,-14,-10,-3,5,11,12,9,2,-7,-13,-15,-12,-5,3,10,12,10,4,-5,-11,-15,-13,-7,1,8,12,11,5,-2,-10,-14,-14,-9,-1,7,11,12,7,0,-8,-14,-14,-10,-3,5,11,12,9,2,-6,-13,-15,-12,-5,3,10,12,10,4,-4,-11,-15,-13,-7,1,8,12,11,6,-2,-10,-14,-14,-9,-1,7,11,12,7,0,-8,-13,-14,-10,-3,5,11,12,9,2,-6,-12,-15,-12,-5,3,9,12,10,4,-4,-11,-14,-13,-7,1,8,12,11,6,-2,-10,-14,-14,-9,-1,6,11,12,7,0,-8,-13,-14,-11,-3,5,11,12,9,2,-6,-12,-15,-12,-5,3,9,12,10,4,-4,-11,-14,-13,-7,1,8,12,11,6,-2,-9,-14,-14,-9,-1,6,11,12,8,0,-8,-13,-14,-11,-3,5,11,12,9,2,-6,-12,-14,-12,-5,3,9,12,10,4,-4,-11,-14,-13,-7,1,8,12,11,6,-2,-9,-14,-14,-9,-1,6,11,12,8,0,-8,-13,-14,-11,-3,5,10,12,9,2,-6,-12,-14,-12,-5,3,9,12,10,4,-4,-11,-14,-13,-7,1,8,12,11,6,-2,-9,-14,-14,-9,-2,6,11,12,8,0,-8,-13,-14,-11,-4,4,10,12,9,2,-6,-12,-14,-12,-6,2,9,12,10,4,-4,-11,-14,-13,-7,0,8,12,11,6,-2,-9,-14,-14,-9,-2,6,11,12,8,1,-7,-13,-14,-11,-4,4,10,12,9,3,-5,-12,-14,-12,-6,2,9,12,11,5,-3,-11,-14,-13,-8,0,8,12,11,6,-1,-9,-14,-14,-9,-2,6,11,12,8,1,-7,-13,-14,-11,-4,4,10,12,9,3,-5,-12,-14,-12,-6,2,9,12,11,5,-3,-10,-14,-13,-8,0,8,12,12,7,-1,-9,-14,-14,-9,-2,6,11,12,8,1,-7,-13,-14,-11,-4,4,10,12,10,3,-5,-12,-14,-12,-6,2,9,12,11,5,-3,-10,-14,-13,-8,0,8,12,12,7,-1,-9,-14,-14,-9,-2,6,11,12,8,1,-7,-13,-14,-11,-4,4,10,12,10,3,-5,-12,-14,-12,-6,2,9,12,11,5,-3,-10,-14,-13,-8,0,8,12,12,7,-1,-9,-14,-14,-10,-2,6,11,12,8,1,-7,-13,-14,-11,-4,4,10,13,10,3,-5,-12,-14,-12,-6,2,9,12,11,5,-3,-10,-14,-13,-8,0,8,12,12,7,-1,-8,-13,-14,-10,-2,6,11,12,9,1,-7,-13,-14,-11,-4,4,10,13,10,3,-5,-11,-14,-12,-6,2,9,12,11,5,-3,-10,-14,-13,-8,0,7,12,12,7,-1,-8,-13,-14,-10,-2,6,11,12,9,2,-6,-12,-14,-11,-4,4,10,13,10,4,-5,-11,-14,-12,-6,2,9,12,11,5,-2,-10,-14,-13,-8,0,7,12,12,7,0,-8,-13,-14,-10,-2,6,11,12,9,2,-6,-12,-14,-11,-4,4,10,13,10,4,-4,-11,-14,-12,-6,2,9,12,11,6,-2,-10,-14,-13,-8,0,7,12,12,7,0,-8,-13,-14,-10,-2,6,11,12,9,2,-6,-12,-14,-11,-4,4,10,13,10,4,-4,-11,-14,-12,-6,2,9,12,11,6,-2,-10,-14,-13,-8,0,7,12,12,7,0,-8,-13,-14,-10,-2,5,11,12,9,2,-6,-12,-14,-11,-4,4,10,13,10,4,-4,-11,-14,-12,-6,2,9,12,11,6,-2,-10,-14,-13,-8,0,7,12,12,8,0,-8,-13,-14,-10,-3,5,11,12,9,2,-6,-12,-14,-11,-5,4,10,13,10,4,-4,-11,-14,-12,-7,1,9,12,11,6,-2,-9,-14,-13,-8,-1,7,12,12,8,0,-8,-13,-14,-10,-3,5,11,13,9,2,-6,-12,-14,-11,-5,3,10,13,10,4,-4,-11,-14,-12,-7,1,9,12,11,6,-2,-9,-14,-13,-8,-1,7,12,12,8,0,-8,-13,-14,-10,-3,5,11,13,9,2,-6,-12,-14,-11,-5,3,10,13,10,4,-4,-11,-14,-13,-7,1,9,12,11,6,-2,-9,-14,-13,-8,-1,7,12,12,8,0,-8,-13,-14,-10,-3,5,11,13,9,2,-6,-12,-14,-11,-5,3,10,13,11,4,-4,-11,-14,-13,-7,1,9,12,12,6,-2,-9,-14,-13,-9,-1,7,12,12,8,0,-7,-13,-14,-10,-3,5,11,13,9,3,-6,-12,-14,-11,-5,3,10,13,11,5,-4,-11,-14,-13,-7,1,8,12,12,6,-1,-9,-14,-13,-9,-1,7,12,12,8,1,-7,-13,-14,-10,-3,5,11,13,10,3,-5,-12,-14,-12,-5,3,10,13,11,5,-3,-10,-14,-13,-7,1,8,12,12,7,-1,-9,-13,-13,-9,-1,7,12,12,8,1,-7,-13,-14,-10,-3,5,11,13,10,3,-5,-12,-14,-12,-5,3,10,13,11,5,-3,-10,-14,-13,-7,1,8,12,12,7,-1,-9,-13,-13,-9,-1,7,12,12,8,1,-7,-13,-14,-10,-3,5,11,13,10,3,-5,-12,-14,-12,-5,3,10,13,11,5,-3,-10,-14,-13,-7,1,8,12,12,7,-1,-9,-13,-13,-9,-1,7,12,12,8,1,-7,-13,-14,-10,-3,5,11,13,10,3,-5,-11,-14,-12,-5,3,10,13,11,5,-3,-10,-14,-13,-7,1,8,12,12,7,-1,-9,-13,-13,-9,-1,7,12,13,9,1,-7,-12,-14,-10,-3,5,11,13,10,3,-5,-11,-14,-12,-5,3,10,13,11,5,-3,-10,-14,-13,-7,1,8,12,12,7,-1,-8,-13,-13,-9,-1,6,12,13,9,1,-7,-12,-14,-10,-3,5,11,13,10,3,-5,-11,-14,-12,-5,3,10,13,11,5,-3,-10,-14,-13,-7,1,8,12,12,7,-1,-8,-13,-13,-9,-1,6,12,13,9,1,-7,-12,-14,-10,-4,5,11,13,10,3,-5,-11,-14,-12,-6,3,9,13,11,5,-3,-10,-14,-13,-7,0,8,12,12,7,-1,-8,-13,-13,-9,-2,6,12,13,9,2,-6,-12,-14,-11,-4,4,11,13,10,4,-5,-11,-14,-12,-6,2,9,13,11,5,-3,-10,-14,-13,-7,0,8,12,12,7,0,-8,-13,-13,-9,-2,6,12,13,9,2,-6,-12,-14,-11,-4,4,11,13,10,4,-4,-11,-14,-12,-6,2,9,13,11,6,-2,-10,-14,-13,-8,0,8,12,12,7,0,-8,-13,-13,-9,-2,6,12,13,9,2,-6,-12,-14,-11,-4,4,11,13,10,4,-4,-11,-14,-12,-6,2,9,13,11,6,-2,-10,-14,-13,-8,0,8,12,12,7,0,-8,-13,-14,-9,-2,6,12,13,9,2,-6,-12,-14,-11,-4,4,11,13,10,4,-4,-11,-14,-12,-6,2,9,13,11,6,-2,-10,-14,-13,-8,0,8,12,12,8,0,-8,-13,-14,-9,-2,6,12,13,9,2,-6,-12,-14,-11,-4,4,11,13,10,4,-4,-11,-14,-12,-6,2,9,13,12,6,-2,-9,-14,-13,-8,0,8,12,12,8,0,-8,-13,-14,-9,-2,6,12,13,9,2,-6,-12,-14,-11,-4,4,11,13,11,4,-4,-11,-14,-12,-6,2,9,13,12,6,-2,-9,-13,-13,-8,0,8,12,12,8,0,-8,-13,-14,-9,-2,6,12,13,9,2,-6,-12,-14,-11,-4,4,10,13,11,4,-4,-11,-14,-12,-6,2,9,13,12,6,-2,-9,-13,-13,-8,0,8,12,12,8,0,-7,-13,-14,-10,-2,6,11,13,9,2,-6,-12,-14,-11,-4,4,10,13,11,4,-4,-11,-14,-12,-6,2,9,13,12,6,-2,-9,-13,-13,-8,0,7,12,13,8,1,-7,-13,-14,-10,-2,6,11,13,10,3,-5,-12,-14,-11,-4,4,10,13,11,5,-3,-10,-14,-12,-6,2,9,13,12,6,-1,-9,-13,-13,-8,0,7,12,13,8,1,-7,-13,-14,-10,-2,6,11,13,10,3,-5,-12,-14,-11,-4,4,10,13,11,5,-3,-10,-14,-12,-6,2,9,13,12,7,-1,-9,-13,-13,-8,0,7,12,13,8,1,-7,-13,-14,-10,-2,5,11,13,10,3,-5,-12,-14,-11,-5,4,10,13,11,5,-3,-10,-14,-12,-6,2,9,13,12,7,-1,-9,-13,-13,-8,-1,7,12,13,8,1,-7,-12,-14,-10,-3,5,11,13,10,3,-5,-11,-14,-11,-5,3,10,13,11,5,-3,-10,-14,-12,-7,1,9,13,12,7,-1,-9,-13,-13,-8,-1,7,12,13,8,1,-7,-12,-14,-10,-3,5,11,13,10,3,-5,-11,-14,-11,-5,3,10,13,11,5,-3,-10,-14,-12,-7,1,9,13,12,7,-1,-9,-13,-13,-8,-1,7,12,13,8,1,-7,-12,-14,-10,-3,5,11,13,10,3,-5,-11,-14,-11,-5,3,10,13,11,5,-3,-10,-14,-12,-7,1,9,13,12,7,-1,-9,-13,-13,-8,-1,7,12,13,9,1,-7,-12,-14,-10,-3,5,11,13,10,3,-5,-11,-14,-11,-5,3,10,13,11,5,-3,-10,-14,-12,-7,1,9,13,12,7,-1,-8,-13,-13,-9,-1,7,12,13,9,1,-7,-12,-14,-10,-3,5,11,13,10,3,-5,-11,-14,-11,-5,3,10,13,11,5,-3,-10,-14,-12,-7,1,9,13,12,7,-1,-8,-13,-13,-9,-1,7,12,13,9,1,-7,-12,-14,-10,-3,5,11,13,10,3,-5,-11,-14,-11,-5,3,10,13,11,5,-3,-10,-14,-12,-7,1,8,13,12,7,0,-8,-13,-13,-9,-1,7,12,13,9,2,-6,-12,-14,-10,-3,5,11,13,10,4,-4,-11,-14,-11,-5,3,10,13,11,6,-2,-10,-13,-12,-7,1,8,13,12,7,0,-8,-13,-13,-9,-1,7,12,13,9,2,-6,-12,-14,-10,-3,5,11,13,10,4,-4,-11,-14,-11,-5,3,10,13,12,6,-2,-10,-13,-12,-7,1,8,13,12,7,0,-8,-13,-13,-9,-1,7,12,13,9,2,-6,-12,-14,-10,-3,5,11,13,10,4,-4,-11,-14,-11,-5,3,10,13,12,6,-2,-9,-13,-12,-7,1,8,13,12,8,0,-8,-13,-13,-9,-1,7,12,13,9,2,-6,-12,-14,-10,-3,5,11,13,11,4,-4,-11,-14,-12,-5,3,10,13,12,6,-2,-9,-13,-13,-7,1,8,13,12,8,0,-8,-13,-13,-9,-1,6,12,13,9,2,-6,-12,-14,-10,-3,5,11,13,11,4,-4,-11,-14,-12,-5,3,10,13,12,6,-2,-9,-13,-13,-7,1,8,13,12,8,0,-8,-13,-13,-9,-2,6,12,13,9,2,-6,-12,-14,-10,-4,4,11,13,11,4,-4,-11,-14,-12,-6,2,10,13,12,6,-2,-9,-13,-13,-7,0,8,13,13,8,0,-8,-13,-13,-9,-2,6,12,13,9,2,-6,-12,-14,-10,-4,4,11,13,11,4,-4,-11,-14,-12,-6,2,9,13,12,6,-2,-9,-13,-13,-7,0,8,13,13,8,0,-7,-13,-13,-9,-2,6,12,13,9,2,-6,-12,-14,-11,-4,4,11,13,11,4,-4,-10,-14,-12,-6,2,9,13,12,6,-2,-9,-13,-13,-8,0,8,13,13,8,0,-7,-13,-13,-9,-2,6,12,13,10,2,-6,-12,-14,-11,-4,4,11,13,11,4,-4,-10,-14,-12,-6,2,9,13,12,6,-2,-9,-13,-13,-8,0,8,13,13,8,1,-7,-13,-13,-9,-2,6,12,13,10,3,-5,-12,-14,-11,-4,4,11,13,11,5,-3,-10,-14,-12,-6,2,9,13,12,6,-1,-9,-13,-13,-8,0,8,13,13,8,1,-7,-12,-13,-9,-2,6,12,13,10,3,-5,-12,-14,-11,-4,4,11,13,11,5,-3,-10,-14,-12,-6,2,9,13,12,7,-1,-9,-13,-13,-8,0,8,13,13,8,1,-7,-12,-13,-9,-2,6,12,13,10,3,-5,-11,-14,-11,-4,4,11,13,11,5,-3,-10,-13,-12,-6,2,9,13,12,7,-1,-9,-13,-13,-8,0,8,13,13,8,1,-7,-12,-13,-9,-2,6,12,13,10,3,-5,-11,-14,-11,-4,4,11,13,11,5,-3,-10,-13,-12,-6,2,9,13,12,7,-1,-9,-13,-13,-8,0,8,13,13,9,1,-7,-12,-13,-9,-2,6,12,13,10,3,-5,-11,-13,-11,-4,4,10,13,11,5,-3,-10,-13,-12,-6,2,9,13,12,7,-1,-8,-13,-13,-8,0,7,12,13,9,1,-7,-12,-13,-10,-2,6,12,13,10,3,-5,-11,-13,-11,-4,4,10,13,11,5,-3,-10,-13,-12,-6,2,9,13,12,7,-1,-8,-13,-13,-8,0,7,12,13,9,1,-7,-12,-13,-10,-2,6,12,13,10,3,-5,-11,-13,-11,-4,4,10,13,11,5,-3,-10,-13,-12,-6,2,9,13,12,7,-1,-8,-13,-13,-8,0,7,12,13,9,1,-6,-12,-13,-10,-3,5,11,13,10,3,-5,-11,-13,-11,-5,4,10,13,11,5,-3,-10,-13,-12,-6,1,9,13,12,7,-1,-8,-13,-13,-8,-1,7,12,13,9,2,-6,-12,-13,-10,-3,5,11,13,10,4,-4,-11,-13,-11,-5,3,10,13,12,6,-2,-10,-13,-12,-7,1,9,13,12,7,0,-8,-13,-13,-8,-1,7,12,13,9,2,-6,-12,-13,-10,-3,5,11,13,10,4,-4,-11,-13,-11,-5,3,10,13,12,6,-2,-10,-13,-12,-7,1,9,13,12,7,0,-8,-13,-13,-8,-1,7,12,13,9,2,-6,-12,-13,-10,-3,5,11,13,11,4,-4,-11,-13,-11,-5,3,10,13,12,6,-2,-9,-13,-12,-7,1,9,13,13,8,0,-8,-13,-13,-8,-1,7,12,13,9,2,-6,-12,-13,-10,-3,5,11,13,11,4,-4,-11,-13,-11,-5,3,10,13,12,6,-2,-9,-13,-12,-7,1,9,13,13,8,0,-8,-13,-13,-8,-1,7,12,13,9,2,-6,-12,-13,-10,-3,5,11,14,11,4,-4,-10,-13,-11,-5,3,10,14,12,7,-1,-8,-12,-12,-7,1,8,12,12,7,0,-7,-12,-12,-8,-1,7,12,12,8,1,-7,-12,-14,-10,-3,5,11,13,10,4,-4,-11,-14,-11,-5,3,10,13,12,6,-2,-9,-13,-12,-7,1,8,13,13,8,0,-8,-13,-13,-9,-1,7,12,13,9,2,-6,-12,-13,-10,-3,5,11,13,11,4,-4,-11,-13,-11,-5,3,10,13,12,6,-2,-9,-13,-12,-7,1,8,13,13,8,0,-8,-13,-13,-9,-1,7,12,13,9,2,-6,-12,-13,-10,-3,5,11,13,11,4,-4,-11,-13,-11,-5,3,10,13,12,6,-2,-9,-13,-12,-7,1,8,13,13,8,0,-7,-12,-13,-9,-1,7,12,13,10,2,-6,-12,-13,-10,-3,5,11,13,11,4,-4,-10,-13,-11,-5,3,10,13,12,6,-2,-9,-13,-12,-7,1,8,13,13,8,0,-7,-12,-13,-9,-1,7,12,13,10,2,-6,-12,-13,-10,-3,5,11,13,11,4,-4,-10,-13,-11,-5,3,10,13,12,6,-2,-9,-13,-12,-7,1,8,13,13,8,1,-7,-12,-13,-9,-1,6,12,13,10,3,-5,-11,-13,-10,-4,5,11,13,11,5,-3,-10,-13,-11,-5,3,10,13,12,6,-1,-9,-13,-12,-7,0,8,13,13,8,1,-7,-12,-13,-9,-2,6,12,13,10,3,-5,-11,-13,-10,-4,4,11,13,11,5,-3,-10,-13,-12,-6,2,10,13,12,7,-1,-9,-13,-12,-7,0,8,13,13,8,1,-7,-12,-13,-9,-2,6,12,13,10,3,-5,-11,-13,-10,-4,4,11,13,11,5,-3,-10,-13,-12,-6,2,10,13,12,7,-1,-9,-13,-12,-7,0,8,13,13,8,1,-7,-12,-13,-9,-2,6,12,13,10,3,-5,-11,-13,-10,-4,4,11,13,11,5,-3,-10,-13,-12,-6,2,9,13,12,7,-1,-9,-13,-13,-8,0,8,13,13,9,1,-7,-12,-13,-9,-2,6,12,13,10,3,-5,-11,-13,-11,-4,4,11,14,11,5,-3,-10,-13,-12,-6,2,9,13,12,7,-1,-8,-13,-13,-8,0,8,13,13,9,1,-7,-12,-13,-9,-2,6,12,13,10,3,-5,-11,-13,-11,-4,4,11,14,11,5,-3,-10,-13,-12,-6,2,9,13,12,7,-1,-8,-13,-13,-8,0,8,13,13,9,1,-7,-12,-13,-9,-2,6,12,14,10,3,-5,-11,-13,-11,-4,4,11,14,12,5,-3,-10,-13,-12,-6,2,9,13,12,7,-1,-8,-13,-13,-8,0,8,13,13,9,1,-6,-12,-13,-9,-2,6,12,14,10,3,-5,-11,-13,-11,-4,4,11,14,12,5,-3,-10,-13,-12,-6,2,9,13,13,7,-1,-8,-13,-13,-8,0,8,13,13,9,2,-6,-12,-13,-9,-2,6,12,14,10,4,-4,-11,-13,-11,-4,4,11,14,12,6,-2,-10,-13,-12,-6,2,9,13,13,7,0,-8,-13,-13,-8,0,8,13,13,9,2,-6,-12,-13,-9,-2,6,12,14,10,4,-4,-11,-13,-11,-4,4,11,14,12,6,-2,-9,-13,-12,-6,2,9,13,13,7,0,-8,-13,-13,-8,0,7,13,13,9,2,-6,-12,-13,-9,-2,6,12,14,11,4,-4,-11,-13,-11,-4,4,10,14,12,6,-2,-9,-13,-12,-6,2,9,13,13,8,0,-8,-13,-13,-8,0,7,13,13,9,2,-6,-12,-13,-10,-2,6,12,14,11,4,-4,-11,-13,-11,-4,4,10,14,12,6,-2,-9,-13,-12,-6,2,9,13,13,8,0,-8,-12,-13,-8,-1,7,13,13,9,2,-6,-12,-13,-10,-3,5,12,14,11,4,-4,-11,-13,-11,-5,3,10,14,12,6,-2,-9,-13,-12,-6,1,9,13,13,8,0,-8,-12,-13,-8,-1,7,13,13,9,2,-6,-12,-13,-10,-3,5,12,14,11,4,-4,-11,-13,-11,-5,3,10,14,12,6,-2,-9,-13,-12,-7,1,9,13,13,8,0,-8,-12,-13,-8,-1,7,12,13,9,2,-6,-12,-13,-10,-3,5,11,14,11,4,-4,-10,-13,-11,-5,3,10,14,12,6,-2,-9,-13,-12,-7,1,9,13,13,8,0,-7,-12,-13,-8,-1,7,12,13,10,2,-6,-12,-13,-10,-3,5,11,14,11,4,-4,-10,-13,-11,-5,3,10,14,12,6,-2,-9,-13,-12,-7,1,9,13,13,8,0,-7,-12,-13,-8,-1,7,12,13,10,2,-6,-11,-13,-10,-3,5,11,14,11,4,-4,-10,-13,-11,-5,3,10,14,12,6,-2,-9,-13,-12,-7,1,9,13,13,8,0,-7,-12,-13,-8,-1,7,12,14,10,3,-5,-11,-13,-10,-3,5,11,14,11,5,-3,-10,-13,-11,-5,3,10,14,12,7,-1,-9,-13,-12,-7,1,9,13,13,8,1,-7,-12,-13,-9,-1,7,12,14,10,3,-5,-11,-13,-10,-3,5,11,14,11,5,-3,-10,-13,-11,-5,3,10,14,12,7,-1,-9,-13,-12,-7,1,9,13,13,8,1,-7,-12,-13,-9,-1,7,12,14,10,3,-5,-11,-13,-10,-3,5,11,14,11,5,-3,-10,-13,-11,-5,3,10,14,12,7,-1,-9,-13,-12,-7,1,8,13,13,9,1,-7,-12,-13,-9,-1,7,12,14,10,3,-5,-11,-13,-10,-3,5,11,14,11,5,-3,-10,-13,-11,-5,3,10,14,12,7,-1,-8,-13,-12,-7,1,8,13,13,9,1,-7,-12,-13,-9,-1,7,12,14,10,3,-5,-11,-13,-10,-3,5,11,14,11,5,-3,-10,-13,-11,-5,3,10,14,12,7,-1,-8,-13,-12,-7,1,8,13,13,9,1,-7,-12,-13,-9,-1,7,12,14,10,3,-5,-11,-13,-10,-3,5,11,14,11,5,-3,-10,-13,-11,-5,3,10,14,12,7,-1,-8,-13,-12,-7,1,8,13,13,9,1,-7,-12,-13,-9,-2,6,12,14,10,3,-5,-11,-13,-10,-4,5,11,14,12,5,-3,-10,-13,-11,-5,2,10,14,13,7,-1,-8,-13,-12,-7,0,8,13,13,9,1,-7,-12,-13,-9,-2,6,12,14,10,3,-5,-11,-13,-10,-4,4,11,14,12,5,-3,-10,-13,-11,-6,2,10,14,13,7,-1,-8,-13,-12,-7,0,8,13,13,9,1,-6,-12,-13,-9,-2,6,12,14,10,3,-5,-11,-13,-10,-4,4,11,14,12,5,-3,-10,-13,-11,-6,2,10,14,13,7,-1,-8,-13,-12,-7,0,8,13,13,9,2,-6,-12,-13,-9,-2,6,12,14,11,4,-4,-11,-13,-10,-4,4,11,14,12,6,-2,-9,-13,-11,-6,2,10,14,13,7,0,-8,-12,-12,-8,0,8,13,13,9,2,-6,-12,-13,-9,-2,6,12,14,11,4,-4,-11,-13,-10,-4,4,11,14,12,6,-2,-9,-13,-12,-6,2,9,14,13,8,0,-8,-12,-12,-8,0,8,13,13,9,2,-6,-12,-13,-9,-2,6,12,14,11,4,-4,-11,-13,-11,-4,4,11,14,12,6,-2,-9,-13,-12,-6,2,9,14,13,8,0,-8,-12,-12,-8,0,8,13,14,9,2,-6,-12,-13,-9,-2,6,12,14,11,4,-4,-10,-13,-11,-4,4,11,14,12,6,-2,-9,-13,-12,-6,2,9,14,13,8,0,-8,-12,-12,-8,0,8,13,14,10,2,-6,-11,-13,-9,-2,6,12,14,11,4,-4,-10,-13,-11,-4,4,11,14,12,6,-2,-9,-13,-12,-6,2,9,14,13,8,0,-7,-12,-12,-8,0,8,13,14,10,2,-6,-11,-13,-9,-2,6,12,14,11,4,-4,-10,-13,-11,-4,4,11,14,12,6,-2,-9,-13,-12,-6,2,9,13,13,8,0,-7,-12,-12,-8,0,8,13,14,10,2,-6,-11,-13,-9,-2,6,12,14,11,4,-4,-10,-13,-11,-4,4,11,14,12,6,-2,-9,-13,-12,-6,2,9,13,13,8,0,-7,-12,-12,-8,0,7,13,14,10,3,-5,-11,-13,-9,-2,6,12,14,11,5,-4,-10,-13,-11,-4,4,11,14,12,6,-2,-9,-13,-12,-6,2,9,13,13,8,1,-7,-12,-12,-8,0,7,13,14,10,3,-5,-11,-13,-9,-3,6,12,14,11,5,-3,-10,-13,-11,-5,4,10,14,12,7,-1,-9,-13,-12,-6,1,9,13,13,8,1,-7,-12,-12,-8,-1,7,13,14,10,3,-5,-11,-13,-10,-3,5,12,14,11,5,-3,-10,-13,-11,-5,3,10,14,12,7,-1,-9,-13,-12,-6,1,9,13,13,8,1,-7,-12,-12,-8,-1,7,13,14,10,3,-5,-11,-13,-10,-3,5,12,14,11,5,-3,-10,-13,-11,-5,3,10,14,12,7,-1,-9,-13,-12,-7,1,9,13,13,9,1,-7,-12,-12,-8,-1,7,13,14,10,3,-5,-11,-13,-10,-3,5,12,14,11,5,-3,-10,-13,-11,-5,3,10,14,13,7,-1,-8,-12,-12,-7,1,9,13,13,9,1,-7,-12,-12,-8,-1,7,13,14,10,3,-5,-11,-13,-10,-3,5,12,14,12,5,-3,-10,-13,-11,-5,3,10,14,13,7,-1,-8,-12,-12,-7,1,9,13,13,9,1,-7,-12,-12,-8,-1,7,13,14,10,3,-5,-11,-13,-10,-3,5,12,14,12,5,-3,-10,-13,-11,-5,3,10,14,13,7,-1,-8,-12,-12,-7,1,9,13,13,9,1,-7,-12,-12,-8,-1,7,13,14,10,3,-5,-11,-13,-10,-3,5,12,14,12,5,-3,-10,-13,-11,-5,3,10,14,13,7,-1,-8,-12,-12,-7,1,9,13,14,9,1,-6,-12,-12,-8,-1,7,13,14,11,4,-5,-11,-13,-10,-3,5,11,14,12,6,-3,-9,-13,-11,-5,3,10,14,13,7,0,-8,-12,-12,-7,1,9,13,14,9,2,-6,-12,-12,-9,-1,7,13,14,11,4,-4,-11,-13,-10,-3,5,11,14,12,6,-2,-9,-13,-11,-5,3,10,14,13,8,0,-8,-12,-12,-7,1,8,13,14,9,2,-6,-11,-12,-9,-1,7,13,14,11,4,-4,-10,-13,-10,-3,5,11,14,12,6,-2,-9,-13,-11,-5,3,10,14,13,8,0,-8,-12,-12,-7,1,8,13,14,9,2,-6,-11,-12,-9,-1,7,12,14,11,4,-4,-10,-13,-10,-3,5,11,14,12,6,-2,-9,-13,-11,-5,3,10,14,13,8,0,-8,-12,-12,-7,1,8,13,14,9,2,-6,-11,-12,-9,-1,7,12,14,11,4,-4,-10,-13,-10,-4,5,11,14,12,6,-2,-9,-12,-11,-5,3,10,14,13,8,0,-8,-12,-12,-7,0,8,13,14,10,2,-6,-11,-12,-9,-2,6,12,14,11,4,-4,-10,-13,-10,-4,4,11,14,12,6,-2,-9,-12,-11,-5,2,10,14,13,8,0,-7,-12,-12,-7,0,8,13,14,10,2,-6,-11,-12,-9,-2,6,12,14,11,4,-4,-10,-13,-10,-4,4,11,14,12,6,-2,-9,-12,-11,-6,2,10,14,13,8,0,-7,-12,-12,-7,0,8,13,14,10,2,-6,-11,-12,-9,-2,6,12,14,11,4,-4,-10,-13,-10,-4,4,11,14,12,6,-2,-9,-12,-11,-6,2,10,14,13,8,0,-7,-12,-12,-7,0,8,13,14,10,2,-5,-11,-12,-9,-2,6,12,14,11,5,-4,-10,-13,-10,-4,4,11,14,12,6,-2,-9,-12,-11,-6,2,10,14,13,8,1,-7,-12,-12,-7,0,8,13,14,10,3,-5,-11,-12,-9,-2,6,12,14,11,5,-3,-10,-13,-10,-4,4,11,14,13,7,-1,-9,-12,-11,-6,2,10,14,13,8,1,-7,-12,-12,-8,0,8,13,14,10,3,-5,-11,-12,-9,-2,6,12,14,12,5,-3,-10,-13,-10,-4,4,11,14,13,7,-1,-8,-12,-11,-6,2,10,14,14,9,1,-7,-12,-12,-8,0,8,13,14,10,3,-5,-11,-12,-9,-2,6,12,14,12,5,-3,-10,-12,-10,-4,4,11,14,13,7,-1,-8,-12,-11,-6,2,9,14,14,9,1,-7,-12,-12,-8,0,8,13,14,10,3,-5,-11,-12,-9,-2,6,12,14,12,5,-3,-10,-12,-10,-4,4,11,14,13,7,-1,-8,-12,-11,-6,2,9,14,14,9,1,-7,-12,-12,-8,0,8,13,14,10,3,-5,-11,-12,-9,-2,6,12,14,12,5,-3,-9,-12,-10,-4,4,11,14,13,7,-1,-8,-12,-11,-6,2,9,14,14,9,1,-6,-11,-12,-8,0,8,13,14,11,3,-5,-11,-12,-9,-2,6,12,14,12,5,-3,-9,-12,-10,-4,4,11,14,13,7,-1,-8,-12,-11,-6,2,9,14,14,9,2,-6,-11,-12,-8,0,7,13,14,11,4,-4,-10,-12,-9,-2,6,12,14,12,6,-2,-9,-12,-10,-4,4,11,14,13,8,0,-8,-12,-11,-6,2,9,14,14,9,2,-6,-11,-12,-8,-1,7,13,14,11,4,-4,-10,-12,-9,-3,5,12,14,12,6,-2,-9,-12,-10,-5,3,11,14,13,8,0,-8,-12,-11,-6,1,9,14,14,9,2,-6,-11,-12,-8,-1,7,13,14,11,4,-4,-10,-12,-9,-3,5,12,14,12,6,-2,-9,-12,-11,-5,3,11,14,13,8,0,-8,-12,-11,-6,1,9,14,14,9,2,-6,-11,-12,-8,-1,7,13,14,11,4,-4,-10,-12,-9,-3,5,12,15,12,6,-2,-9,-12,-11,-5,3,11,14,13,8,0,-7,-12,-11,-6,1,9,14,14,10,2,-6,-11,-12,-8,-1,7,13,14,11,4,-4,-10,-12,-9,-3,5,12,15,12,6,-2,-9,-12,-11,-5,3,10,14,13,8,0,-7,-12,-11,-7,1,9,14,14,10,2,-6,-11,-12,-8,-1,7,13,15,11,4,-4,-10,-12,-10,-3,5,12,15,13,6,-2,-9,-12,-11,-5,3,10,14,14,8,0,-7,-12,-11,-7,1,9,14,14,10,2,-5,-11,-12,-8,-1,7,13,15,11,5,-4,-10,-12,-10,-3,5,12,15,13,7,-2,-9,-12,-11,-5,3,10,14,14,8,1,-7,-12,-11,-7,1,9,14,14,10,3,-5,-11,-12,-8,-1,7,13,15,12,5,-3,-10,-12,-10,-3,5,12,15,13,7,-1,-8,-12,-11,-5,3,10,14,14,9,1,-7,-11,-11,-7,1,9,14,14,10,3,-5,-11,-12,-8,-1,7,13,15,12,5,-3,-10,-12,-10,-3,5,12,15,13,7,-1,-8,-12,-11,-5,3,10,14,14,9,1,-7,-11,-11,-7,1,9,14,14,10,3,-5,-11,-12,-8,-1,7,13,15,12,5,-3,-9,-12,-10,-3,5,12,15,13,7,-1,-8,-12,-11,-5,3,10,14,14,9,1,-7,-11,-11,-7,1,9,14,15,11,3,-5,-10,-12,-8,-1,7,13,15,12,5,-3,-9,-12,-10,-3,5,12,15,13,7,-1,-8,-12,-11,-5,3,10,14,14,9,1,-6,-11,-11,-7,1,8,14,15,11,3,-5,-10,-12,-8,-1,7,13,15,12,5,-3,-9,-12,-10,-3,5,12,15,13,7,-1,-8,-12,-11,-5,3,10,14,14,9,1,-6,-11,-11,-7,1,8,14,15,11,4,-4,-10,-12,-8,-2,7,13,15,12,6,-3,-9,-12,-10,-4,5,11,15,13,7,0,-8,-12,-11,-5,2,10,14,14,9,2,-6,-11,-11,-7,0,8,14,15,11,4,-4,-10,-12,-9,-2,6,13,15,12,6,-2,-9,-12,-10,-4,4,11,15,13,8,0,-8,-12,-11,-5,2,10,14,14,9,2,-6,-11,-11,-7,0,8,14,15,11,4,-4,-10,-12,-9,-2,6,13,15,12,6,-2,-9,-12,-10,-4,4,11,15,14,8,0,-7,-11,-11,-6,2,10,14,14,10,2,-6,-11,-11,-7,0,8,14,15,11,4,-4,-10,-12,-9,-2,6,13,15,13,6,-2,-9,-12,-10,-4,4,11,15,14,8,0,-7,-11,-11,-6,2,10,14,14,10,2,-6,-11,-11,-7,0,8,14,15,11,4,-4,-10,-12,-9,-2,6,13,15,13,6,-2,-9,-12,-10,-4,4,11,15,14,8,0,-7,-11,-11,-6,2,10,15,15,10,2,-5,-11,-11,-7,0,8,14,15,12,4,-4,-10,-12,-9,-2,6,13,15,13,7,-2,-8,-12,-10,-4,4,11,15,14,8,1,-7,-11,-11,-6,2,10,15,15,10,3,-5,-11,-11,-7,0,8,14,15,12,5,-3,-10,-12,-9,-2,6,13,15,13,7,-1,-8,-11,-10,-4,4,11,15,14,9,1,-7,-11,-11,-6,2,10,15,15,10,3,-5,-10,-11,-7,0,8,14,15,12,5,-3,-9,-12,-9,-2,6,13,15,13,7,-1,-8,-11,-10,-4,4,11,15,14,9,1,-7,-11,-11,-6,2,10,14,15,10,3,-5,-10,-11,-7,0,8,14,15,12,5,-3,-9,-11,-9,-2,6,12,15,13,7,-1,-8,-11,-10,-4,4,11,15,14,9,1,-6,-11,-11,-6,2,9,14,15,11,3,-5,-10,-11,-7,0,8,14,15,12,5,-3,-9,-11,-9,-2,6,12,15,13,7,-1,-8,-11,-10,-4,4,11,15,14,9,1,-6,-11,-11,-6,2,9,14,15,11,3,-5,-10,-11,-8,0,8,14,15,12,5,-3,-9,-11,-9,-2,6,12,15,13,7,-1,-8,-11,-10,-4,4,11,15,14,9,1,-6,-11,-11,-6,2,9,14,15,11,3,-4,-10,-11,-8,0,8,14,15,12,6,-3,-9,-11,-9,-2,6,12,15,14,7,-1,-8,-11,-10,-4,4,11,15,14,9,2,-6,-11,-11,-6,1,9,14,15,11,4,-4,-10,-11,-8,-1,7,13,15,12,6,-2,-9,-11,-9,-3,5,12,15,14,8,0,-8,-11,-10,-4,3,11,15,14,9,2,-6,-11,-11,-6,1,9,14,15,11,4,-4,-10,-11,-8,-1,7,13,15,12,6,-2,-9,-11,-9,-3,5,12,15,14,8,0,-8,-11,-10,-5,3,11,15,14,9,2,-6,-11,-11,-6,1,9,14,15,11,4,-4,-10,-11,-8,-1,7,13,15,12,6,-2,-9,-11,-9,-3,5,12,15,14,8,0,-8,-11,-10,-5,3,11,15,14,9,2,-6,-11,-11,-6,1,9,14,15,11,4,-4,-10,-11,-8,-1,7,13,15,12,6,-3,-9,-12,-9,-3,5,12,15,13,7,-1,-8,-11,-10,-5,3,11,15,14,9,1,-6,-11,-11,-6,1,9,14,15,11,3,-5,-10,-12,-8,-1,7,13,15,12,5,-3,-9,-12,-9,-3,5,12,15,13,7,-1,-8,-12,-10,-5,3,10,15,14,9,1,-7,-11,-11,-7,1,9,14,15,10,3,-5,-11,-12,-8,-1,7,13,15,12,5,-3,-10,-12,-10,-3,5,12,15,13,7,-1,-9,-12,-11,-5,3,10,14,14,8,0,-7,-12,-12,-7,1,9,14,14,10,2,-6,-11,-12,-8,-1,7,13,14,11,4,-4,-10,-13,-10,-3,5,11,14,12,6,-3,-9,-13,-11,-5,3,10,14,13,7,-1,-8,-13,-12,-7,1,8,13,13,8,1,-7,-12,-13,-9,-1,7,12,13,10,2,-6,-12,-13,-10,-3,5,11,13,10,4,-4,-11,-14,-12,-5,3,10,13,11,5,-3,-10,-14,-13,-7,1,8,12,12,6,-2,-9,-14,-14,-9,-1,6,11,12,7,0,-8,-14,-15,-11,-3,5,10,12,8,1,-7,-13,-15,-12,-5,3,9,11,9,2,-6,-13,-16,-14,-7,1,7,11,9,3,-6,-13,-16,-15,-9,-1,6,10,9,3,-5,-13,-17,-16,-11,-3,4,9,8,3,-4,-12,-17,-18,-13,-5,2,7,8,3,-4,-12,-18,-19,-15,-7,0,6,7,3,-4,-13,-19,-20,-17,-9,-1,5,6,2,-5,-13,-19,-21,-18,-11,-3,3,5,1,-6,-14,-21,-23,-20,-13,-5,2,3,0,-7,-16,-22,-24,-21,-14,-6,0,2,-1,-9,-17,-24,-25,-22,-15,-7,-1,1,-3,-11,-19,-25,-26,-22,-14,-6,-1,-1,-6,-14,-22,-26,-26,-20,-11,-3,1,-1,-7,-16,-23,-25,-21,-13,-4,3,4,0,-8,-16,-18,-15,-6,4,12,14,10,2,-5,-5,2,14,24,26,19,6,-4,-4,4,-7,-85,-291,-675,-1235,-1875,-2374,-2383,-1466,814,4760,10392,17323,24685,31163,35137,34948,29233,17278,-695,-23368,-48379,-72564,-92399,-104558,-106481,-96853,-75896,-45407,-8537,30650,67751,98640,119995,129678,126911,112253,87414,54969,18032,-20051,-55975,-86683,-109558,-122579,-124478,-114881,-94416,-64744,-28487,10967,49793,84129,110529,126363,130121,121567,101717,72677,37357,-868,-38495,-72206,-99106,-116916,-124103,-119984,-104795,-79713,-46831,-9040,30180,67074,97993,119810,130288,128363,114268,89496,56601,18876,-20028,-56490,-87253,-109682,-121932,-123040,-112951,-92513,-63422,-28142,10250,48275,82345,109111,125834,130724,123177,103890,74789,38812,-446,-39147,-73629,-100770,-118245,-124680,-119691,-103852,-78604,-46134,-9227,28912,64877,95329,117302,128520,127685,114686,90664,57934,19741,-20111,-57695,-89402,-112312,-124459,-124955,-113999,-92769,-63268,-28125,9605,46652,79753,105891,122552,127984,121426,103266,75073,39494]
    coef_real = np.array(coef_real,np.int32)
    coef_imag = np.array(coef_imag,np.int32)
    
    coef_real = fftshift(coef_real)
    coef_imag = fftshift(coef_imag)
    coef_real = coef_real[3840:4352]
    coef_imag = coef_imag[3840:4352]

    coef_real_unsigned = np.where(coef_real<0,coef_real+(2**18),coef_real)
    coef_imag_unsigned = np.where(coef_imag<0,coef_imag+(2**18),coef_imag)
    coefI = coef_real_unsigned.tolist()
    coefQ = coef_imag_unsigned.tolist()
    await ifft_filt_write(axil_master,dut,0,0,16,coefI,coefQ)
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
    sink_task = cocotb.start_soon(check_ifft_proc_out(dut,axis_sink,test_config,coef_real,coef_imag,data_to_send))


    matdict = {}
    matdict['data'] = data_to_send
    matdict['float_data'] = fftdata
    io.savemat('ifft_testin.mat', matdict)

    # Next we probably want to start sending packets.
    datagen_result=await gen_ifft_proc_in(dut,axis_source,test_config,data_to_send)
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
subband_configifft0 = sg_sched_subband_config(stream_num=[0x0,0x4,0x8,0xc],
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
                                              ethquantize=[4,5,6,7])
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
                                              ethquantize=[8,9,10,11])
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
                                              ethquantize=[12,13,14,15])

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
                                              ethquantize=[0,1,2,3])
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
                                              ethquantize=[6,5,4,3])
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
                                              ethquantize=[5,4,3,2])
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
                                              ethquantize=[1,2,3,4])

# For basic config we only test a single bank
subbandconfig_ifft_basic =[[subband_configifft0,subband_configifft1,subband_configifft2,subband_configifft3]]
subbandconfig_ifft_swapping =[[subband_configifft0,subband_configifft1,subband_configifft2,subband_configifft3],[subband_configifft4,subband_configifft5,subband_configifft6,subband_configifft7]]

basic_config = sg_sched_params(512,[512-4],[524288],[0],subbandconfig_ifft_basic,16,512)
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

set_top_level(top_level="dbe_subband_generator_ifft_processor_cocotb_1_0", top_level_type="entity", top_level_library="siriushdl")


