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
from vcst.utils import set_top_level # pyright: ignore[reportMissingImports]
from sirius_python.sirius_hdl_coco_helpers_1_0 import parameterize_test
from cocotb.triggers import Timer,RisingEdge,FallingEdge,with_timeout # pyright: ignore[reportMissingImports]
from cocotbext.axi import AxiStreamBus,AxiLiteBus,AxiStreamSource,AxiStreamSink,AxiLiteMaster,AxiStreamFrame # pyright: ignore[reportMissingImports]
from decimal import Decimal
from sirius_python.sirius_hdl_coco_helpers_1_0 import reset_dut,sg_sched_params,release_axi_reset,sg_sched_subband_config
#from cocotb_subband_generator_helpers import gen_header_word,ifft_filt_write,subband_config_write,start_scheduler,ifft_proc_model
import sirius_python.cocotb_subband_generator_helpers as sg_helpers
from sirius_python.sirius_mmap import dbe_proto_top_consts as dbe_mm
import logging
import itertools
import numpy as np
from sirius_python.math_fft_engine_1_0 import twiddle_gen,pfft
from sirius_python.math_round_sat_1_0 import roundsat
from scipy import io
from sirius_python.sirius_hdl_coco_helpers_1_0 import output_file_path
from scipy.fft import fft, ifft,fftshift
import math
from sirius_python.dbe_subband_generator_nco_model_1_0 import DbeSubbandGeneratorNco

async def tb_load_roms(dut, nco):
  hdlFullCosineLut = np.zeros(2**(nco.lutTableDepthLog+2), dtype=np.int32)
  hdlFullSineLut = np.zeros(2**(nco.lutTableDepthLog+2), dtype=np.int32)
  for addr in range(2**(nco.lutTableDepthLog+2)):
    dut.i_phase_addr.value = addr
    await Timer(1, unit="ns") # type: ignore
    hdlFullCosineLut[addr] = nco.to_signed_int(int(dut.o_cosine_rom.value), nco.bitsPerIQ)
    hdlFullSineLut[addr] = nco.to_signed_int(int(dut.o_sine_rom.value), nco.bitsPerIQ)

  nco.hdlFullCosineLut = hdlFullCosineLut 
  nco.hdlFullSineLut = hdlFullSineLut 

async def check_ifft_proc_out(dut,axis_sink,test_config:sg_sched_params,coefI,coefQ,data_to_send,nco):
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
        expected_header_int = sg_helpers.gen_header_word( sample_count=sample_count,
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
        pydata = np.squeeze(sg_helpers.ifft_proc_model(coefI,coefQ,data_to_send[dstart:dend],test_config.subbandconfig_ifft[bnk_id][sinkid].ifft_scale_sched[sbidx],test_config.subbandconfig_ifft[bnk_id][sinkid].postifftdecimation[sbidx],test_config.subbandconfig_ifft[bnk_id][sinkid].subband_overlap[sbidx]//(8192//512),test_config.subbandconfig_ifft[bnk_id][sinkid].postifftgain[sbidx],sample_count,test_config.subbandconfig_ifft[bnk_id][sinkid].nco_dither[sbidx],test_config.subbandconfig_ifft[bnk_id][sinkid].ncofreq[sbidx],test_config.subbandconfig_ifft[bnk_id][sinkid].ncophase[sbidx],nco,idx))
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
        io.savemat(output_file_path('ifft_testout.mat'), matdict)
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
              header = sg_helpers.gen_header_word( sample_count=sample_count,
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
      for waitidx in range(22): # The spacing at 8192 FFT is 224 frequency cells between FFTs, with 4 IFFTs implemented this processor will typically not be assigned again for quite some time
                                    # example 
                                    # IFFT0 = 1000 (start)
                                    # IFFT1 = 1224 (Start)
                                    # IFFT2 = 1448 (Start)
                                    # IFFT3 = 1672 (start)
                                    # IFFT0 (processing 4) = 1896
                                    # Since we are processing 512 cells, IFFT0 ended with 1511 (inclusive)  1896-1512 = 384/16 = 24-2(header/footer) = 22 cycles between packets
                                    # This ASSUMES the clock rate is high enough that buffering isn't being used to save the day.  [by taking advantage of the extra clocks at the beginning/end of the FFT that exist because we don't process ~20% of bandwidth]
                                    # But that should be the case, as the real block plans to use 1024 IFFT
                                    # What would this be for 1024?
                                    # IFFT0 = 1000 (Start)
                                    # IFFT1 = 1448
                                    # IFFT2 = 1896
                                    # IFFT3 = 2344
                                    # IFFT0(4) = 2792 (start)  IFFT0 ended with 2023 (inclusive), 2792-2024 = 768/16 = 48-2 (header/footer) = 46 cycles between packets [which is why we sim the harder 512 case]
          await RisingEdge(dut.dsp_clk)
      # Prep for the next packet to transmit
      if input_packet>20:
          cc_flag=0
      if input_packet>25:
          link_valid=1
    return packets_to_sim

async def sg_scheduler_test(dut,test_config:sg_sched_params,nco,idle_inserter=None,backpressure_inserter=None):
    
    packets_to_sim = test_config.packets_to_sim
    samples_per_dword = test_config.samples_per_dword  # sample size of 12bits is assumed in python

    axis_source = AxiStreamSource(bus=AxiStreamBus.from_prefix(dut, prefix="input_message"), clock=dut.dsp_clk, reset=dut.dsp_reset)
    axis_source.log.setLevel(logging.WARN)
    axis_sink = AxiStreamSink(bus=AxiStreamBus.from_prefix(entity=dut,prefix="output_message"),clock=dut.dsp_clk, reset=dut.dsp_reset)

    axis_sink.log.setLevel(logging.WARN)


    axil_master = AxiLiteMaster(AxiLiteBus.from_prefix(entity=dut, prefix="aximm"),
                                dut.aximm_clk,
                                dut.aximm_reset)
    axil_master.write_if.log.setLevel(logging.WARN) # type: ignore
    axil_master.read_if.log.setLevel(logging.WARN) # type: ignore
    if idle_inserter is not None:
        axis_source.set_pause_generator(idle_inserter())
    if backpressure_inserter is not None:
        axis_sink.set_pause_generator(backpressure_inserter[0]())
    await tb_load_roms(dut, nco)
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
    await sg_helpers.ifft_filt_write(axil_master,dut,dbe_mm.ADDR_DBE_SUBBAND_GENERATOR_IFFTPROCESSOR0,coefI,coefQ)
    await Timer(time=Decimal(value=1000), unit="ns")
    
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
    sink_task = cocotb.start_soon(check_ifft_proc_out(dut,axis_sink,test_config,coef_real,coef_imag,data_to_send,nco)) # pyright: ignore[reportAttributeAccessIssue]


    matdict = {}
    matdict['data'] = data_to_send
    matdict['float_data'] = fftdata
    io.savemat(output_file_path('ifft_testin.mat'), matdict)

    # Next we probably want to start sending packets.
    datagen_result=await gen_ifft_proc_in(dut,axis_source,test_config,data_to_send)
    sink_result=await with_timeout(trigger=sink_task,timeout_time=5000,timeout_unit='ns')
    #sinkb_result=await with_timeout(trigger=sinka_task,timeout_time=5000,timeout_unit='ns')
    #sinkc_result=await with_timeout(trigger=sinka_task,timeout_time=5000,timeout_unit='ns')
    #sinkd_result=await with_timeout(trigger=sinka_task,timeout_time=5000,timeout_unit='ns')

    dut._log.info(f"Sent {datagen_result} packets Received {sink_result} Packets Successfully")       
    cocotb.pass_test("Test passed.")

# The default expect errors configures to wait for Lane Lock and also to expect a CRC error on first check
logging.basicConfig(level=logging.WARN)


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
nco = DbeSubbandGeneratorNco(samplesPerWord, bitsPerIQ, phaseAccumBits, lutTableDepthLog, ditherScalarLog, ditherPrngMaxPhaseBits, hdlFullCosineLut=None, hdlFullSineLut=None) # type: ignore

# to test the parsing at different shifts we shift subband_center by 225
# since 225 mod 16 = 1, that causes all possible 16 shifts to be tested at least once
subband_configifft0 = sg_sched_subband_config(stream_num=[0x0,0x4,0x8,0xc],
                                              ifft_scale_sched=[0xde,0xad,0xbe,0xef],
                                              ifft_size=[9,9,9,9],
                                              postifftgain=[65536,32768,16384,8192],
                                              ncofreq=[0x0,0x12321,0xDEADBEEF,0xFEEDBEEF],
                                              ncophase=[0x567890123,0x678901234,0x789012345,0x890123456],
                                              nco_dither=[0x0,0x0,0x0,0x0],
                                              subband_center=[1000,1900,2800,3700],
                                              subband_overlap=[6144,6144,6144,6144],
                                              outputgain=[65536,32768,16384,8192],
                                              postifftdecimation=[1,1,1,1],
                                              ethquantize=[0,1,2,3])
subband_configifft1 = sg_sched_subband_config(stream_num=[0x1,0x5,0x9,0xd],
                                              ifft_scale_sched=[0xde,0xad,0xbe,0xef],
                                              ifft_size=[9,9,9,9],
                                              postifftgain=[0x8003,0x8002,0x8001,0x8000],
                                              ncofreq=[0x0,0x523424,0x23423,0x125343],
                                              ncophase=[0x789012345,0x567890123,0x678901234,0x890123456],
                                              nco_dither=[0x0,0x0,0x0,0x0],
                                              subband_center=[1225,2125,3025,3925],
                                              subband_overlap=[6144,6144,6144,6144],
                                              outputgain=[0x9000,0x9001,0x9002,0x9003],
                                              postifftdecimation=[0,1,2,4],
                                              ethquantize=[4,5,6,7])
subband_configifft2 = sg_sched_subband_config(stream_num=[0x2,0x6,0xA,0xe],
                                              ifft_scale_sched=[0xde,0xad,0xbe,0xef],
                                              ifft_size=[9,9,9,9],
                                              postifftgain=[0x8003,0x8002,0x8001,0x8000],
                                              ncofreq=[0x0,0x0,0x0,0x0],
                                              ncophase=[0x678901234,0x567890123,0x789012345,0x890123456],
                                              nco_dither=[0x0,0x0,0x0,0x0],
                                              subband_center=[1450,2350,3250,4150],
                                              subband_overlap=[6144,6144,6144,6144],
                                              outputgain=[0x9000,0x9001,0x9002,0x9003],
                                              postifftdecimation=[0,1,2,4],
                                              ethquantize=[8,9,10,11])
subband_configifft3 = sg_sched_subband_config(stream_num=[0x3,0x7,0xb,0xf],
                                              ifft_scale_sched=[0xde,0xad,0xbe,0xef],
                                              ifft_size=[9,9,9,9],
                                              postifftgain=[0x8003,0x8002,0x8001,0x8000],
                                              ncofreq=[0x0,0x0,0x0,0x0],
                                              ncophase=[0x890123456,0x678901234,0x789012345,0x567890123],
                                              nco_dither=[0x0,0x0,0x0,0x0],
                                              subband_center=[1675,2575,3475,4375],
                                              subband_overlap=[6144,6144,6144,6144],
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
                                              subband_overlap=[6144,6144,6144,6144],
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
                                              subband_overlap=[6144,6144,6144,6144],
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
                                              subband_overlap=[6144,6144,6144,6144],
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
                                              subband_overlap=[6144,6144,6144,6144],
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

parameterize_test(sg_scheduler_test,"IfftProcNoWait",basic_config,nco,None,None)
#parameterize_test(sg_scheduler_test,"SchedulerPauseInput16",basic_config_div2,cycle_pause_16,None)
#parameterize_test(sg_scheduler_test,"SchedulerPauseOutput16",basic_config,None,[cycle_pause_16,cycle_pause_16,cycle_pause_16,cycle_pause_16])
#parameterize_test(sg_scheduler_test,"SchedulerPauseInputEveryOther",basic_config,cycle_pause_everyother,None)
#parameterize_test(sg_scheduler_test,"SchedulerPauseoutputEveryOther",basic_config,None,[cycle_pause_everyother,cycle_pause_everyother,cycle_pause_everyother,cycle_pause_everyother])
#parameterize_test(sg_scheduler_test,"SchedulerNoWaitSwapping",swapping_config,None,None)

set_top_level(top_level="dbe_subband_generator_ifft_processor_cocotb_1_0", top_level_type="entity", top_level_library="siriushdl")


