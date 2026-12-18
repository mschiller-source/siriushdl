#--------------------------------------------------------------------------------
#--
#-- Unit name:  cocotb_math_casper_wb_fft_dbe_axi_2_0
#-- Created by: Matthew Schiller
#-- Created on: Jan 21, 2025
#-- Description: CoCoTB Testbench for FFT/IFFT Wrapper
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
from cocotb_subband_generator_helpers import gen_header_word,subband_config_write,start_scheduler
from sirius_python.sirius_mmap import dbe_proto_top_consts as dbe_mm
import logging
import itertools
import numpy as np
import math
from sirius_python.math_fft_engine_1_0 import twiddle_gen,pfft,twiddle_file_dir
from sirius_python.math_round_sat_1_0 import roundsat
from scipy import io
from sirius_python.sirius_hdl_coco_helpers_1_0 import output_file_path


async def check_fft_data(dut,axis_sink,packets_to_expect,data_in_to_fft,scale_sched):
    fftsize = int(dut.g_fft_size.value)
    #fftsize_log2 = np.log2(fftsize)
    fftsize_log2 = int(math.log2(fftsize))
    dout_width = int(dut.g_input_width.value)
    samp_mask = (2**dout_width)-1
    samples_per_dword = int(dut.g_wb_factor.value)
    #bytes_per_word = math.ceil(dout_width*samples_per_dword*2/8.0)
    bytes_per_word = 144
    input_packet_size = (fftsize//samples_per_dword)  # does not include header/footer
    sample_count = int(0xdeadbe00)
    sample_idx = 0
    do_fft = dut.g_do_fft.value
    assert fftsize<=65536,"FFTSize over 65536 not implemented in testbench"
 
    vhdl_cdata = np.zeros([packets_to_expect,fftsize],np.complex128)
    for packetidx in range(packets_to_expect):
        expected_header_int = gen_header_word(  sample_count=sample_count,
                                        samples_per_packet=int(input_packet_size*samples_per_dword),
                                        link_valid=1,
                                        cc_flag=1,
                                        fft_scale_schedule=int(scale_sched),
                                        ifft_scale_sched=int(scale_sched),
                                        ifft_size=int(fftsize_log2))
        expected_header_bytes = expected_header_int.to_bytes(bytes_per_word,'little')
        frame=await axis_sink.recv()
        dut._log.info(f"Processing output Packet {packetidx} of {packets_to_expect}")
        print(f"Processing output Packet {packetidx} of {packets_to_expect}")
        message = frame.tdata
        if dut.g_use_footer.value:
          assert len(message)==bytes_per_word*(input_packet_size+2),f" Packet {packetidx} has unexpected length"
        else:
          assert len(message)==bytes_per_word*(input_packet_size+1),f" Packet {packetidx} has unexpected length"
        rcved_header = message[0:bytes_per_word]
        rcved_header_int = int.from_bytes(rcved_header,'little',signed=False)
        assert rcved_header==expected_header_bytes,f"pckidx = {packetidx} Header not expected\n received {rcved_header_int:#x}\n expected {expected_header_int:#x}"
        # To check data we first need to parse the byte stream
        # and convert to a list of ints (Which we can then convert to numpy array)
        #vhdli = []
        #vhdlq = []
        for widx in range(input_packet_size):
            expected_word_int:int = 0
            # skip the header word in our indexing.
            hex_to_check = message[(widx+1)*bytes_per_word:(widx+2)*bytes_per_word]
            int_to_check = int.from_bytes(hex_to_check,'little',)
            # now we need to convert to dout_width samples and store it as a variable
            for sidx in range(samples_per_dword):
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
                vhdl_cdata[packetidx,sidx+widx*samples_per_dword]=vhdli + 1j*vhdlq
                    
        g_bits_to_round_off = np.zeros(fftsize_log2)
        g_output_width = dout_width * np.ones(fftsize_log2)
        for bit_idx in range(0,fftsize_log2):
            bit = (scale_sched >> bit_idx) & 1
            if bit==1:
                g_bits_to_round_off[bit_idx]=1
            else:
                g_bits_to_round_off[bit_idx]=0
        if do_fft:
            expected_cdata,stagedebug=pfft(data_in_to_fft[packetidx*fftsize:(packetidx+1)*fftsize],fftsize_log2,18,1,1,g_output_width,g_bits_to_round_off,1,dut.g_bitrev_input.value,dut.g_bitrevoutput.value,not(do_fft),twiddle_file_dir())
        elif dut.g_use_fftshift.value:
            # do the FFTshift before the FFT, because this is an IFFT
            expected_cdata,stagedebug=pfft(np.fft.fftshift(data_in_to_fft[packetidx*fftsize:(packetidx+1)*fftsize]),fftsize_log2,18,1,1,g_output_width,g_bits_to_round_off,1,dut.g_bitrev_input.value,dut.g_bitrevoutput.value,not(do_fft),twiddle_file_dir())
        else:
            expected_cdata,stagedebug=pfft(data_in_to_fft[packetidx*fftsize:(packetidx+1)*fftsize],fftsize_log2,18,1,1,g_output_width,g_bits_to_round_off,1,dut.g_bitrev_input.value,dut.g_bitrevoutput.value,not(do_fft),twiddle_file_dir())            
        matdict = {}
        matdict['vhdl_cdata'] = np.squeeze(vhdl_cdata[packetidx,:])
        matdict['stagedebug'] = stagedebug
        #matdict['vhdl_cdata'] = vhdl_cdata
        if dut.g_use_fftshift.value and dut.g_bitrevoutput.value and do_fft:
            matdict['expected_cdata'] = np.squeeze(np.fft.fftshift(expected_cdata))
        else:
            matdict['expected_cdata'] = np.squeeze(expected_cdata)
        matdict['input_cdata'] = data_in_to_fft
        io.savemat(output_file_path('fft_testout.mat'), matdict)

        if dut.g_use_fftshift.value and dut.g_bitrevoutput.value and do_fft:        
            assert  np.array_equal(np.squeeze(np.fft.fftshift(expected_cdata)),np.squeeze(vhdl_cdata[packetidx,:])),f"Packet {packetidx} (fftshift) Data did not match as expected expected_cdata shape{expected_cdata.shape} vhdl_cdata shape{vhdl_cdata.shape}"    
        else:
            assert  np.array_equal(np.squeeze(expected_cdata),np.squeeze(vhdl_cdata[packetidx,:])),f"Packet {packetidx} Data did not match as expected expected_cdata shape{expected_cdata.shape} vhdl_cdata shape{vhdl_cdata.shape}"


        # But we need to figure out the full path to the Twiddle ram before we do that.
        sample_count = sample_count + fftsize




    return packetidx # type: ignore



async def gen_fft_input_data(dut,axis_source,packets_to_send,scale_sched,data_to_send):
    fftsize = int(dut.g_fft_size.value)
    #fftsize_log2 = np.log2(fftsize)
    fftsize_log2 = int(math.log2(fftsize))
    din_width = int(dut.g_input_width.value)
    samples_per_dword = int(dut.g_wb_factor.value)
    #bytes_per_word = math.ceil(din_width*samples_per_dword*2/8.0)
    bytes_per_word = 144 # we use a 1152bit bus, even when using less total bytes in the word, eg when g_wb_factor=1
    input_packet_size = (fftsize//samples_per_dword)  # does not include header/footer
    sample_count = 0xdeadbe00
    sample_idx = 0
    # convert to from signed 12-bit to unsigned 12-bit
    data_to_send_itemp =np.real(data_to_send)
    data_to_send_itemp = np.where(data_to_send_itemp<0,data_to_send_itemp+(2**din_width),data_to_send_itemp)
    data_to_send_qtemp = np.imag(data_to_send)
    data_to_send_qtemp = np.where(data_to_send_qtemp<0,data_to_send_qtemp+(2**din_width),data_to_send_qtemp)
    for input_packet in range(packets_to_send):
      dut._log.info(f"Sending Input Packet {input_packet} of {packets_to_send} ")
      if dut.g_use_footer.value:
          packet_size_withhdrftr = input_packet_size+2
      else:
          packet_size_withhdrftr = input_packet_size+1
      for widx in range(packet_size_withhdrftr):
          if widx==0:
              header = gen_header_word(  sample_count=int(sample_count),
                                              samples_per_packet=input_packet_size*samples_per_dword,
                                              link_valid=1,
                                              cc_flag=1,
                                              fft_scale_schedule=int(scale_sched),
                                              ifft_scale_sched=int(scale_sched),
                                              ifft_size=fftsize_log2)
              dut._log.info(f"Sending Header {header:#x} = {header}")
              dword=(header.to_bytes(bytes_per_word,'little'))
          elif widx==input_packet_size+1:
              #footer word send as zero
              word_to_send = 0
              dword = dword + word_to_send.to_bytes(bytes_per_word,'little') # type: ignore
          else:
              # Data word
              word_to_send = 0
              for sidx in range(samples_per_dword):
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
              sample_count = sample_count + samples_per_dword
      await axis_source.send(dword) # type: ignore
      await axis_source.wait()
      for waitidx in range(24): # 24clocks between packets should create darn near 8GSPS*1.3333 = 10.667GSPS at 700MHz.
          await RisingEdge(dut.dsp_clk)
    return packets_to_send
async def fft_message_test(dut,packets_to_send,idle_inserter=None,backpressure_inserter=None):
    dut._log.info(f"FFTShift = {dut.g_use_fftshift.value} Revorder = {dut.g_bitrevoutput.value}")
    packets_to_sim = packets_to_send
    
    axis_source = AxiStreamSource(bus=AxiStreamBus.from_prefix(dut, prefix="input_message"), clock=dut.dsp_clk, reset=dut.dsp_reset)
    axis_source.log.setLevel(logging.WARN)
    axis_sink = AxiStreamSink(bus=AxiStreamBus.from_prefix(entity=dut,prefix="output_message"),clock=dut.dsp_clk, reset=dut.dsp_reset)
    axis_sink.log.setLevel(logging.WARN)


    if idle_inserter is not None:
        axis_source.set_pause_generator(idle_inserter())
    if backpressure_inserter is not None:
        axis_sink.set_pause_generator(backpressure_inserter())

    #await reset_dut(resetsig=dut.aximm_reset,clksig=dut.aximm_clk, duration_ns=500)
    dut._log.info(f"Releasing AXI/DSP Resets")
    await reset_dut(resetsig=dut.dsp_reset,clksig=dut.dsp_clk, duration_ns=500)

    await Timer(time=Decimal(value=1000), unit="ns")

    
   

    fftsize = int(dut.g_fft_size.value)

    fftsize_log2 = np.log2(fftsize)
    fftsize_log2 = fftsize_log2.astype(int)

    # Next we probably want to start sending packets.
    scale_sched = 0
    for stage in range(0,fftsize_log2):
        if (stage % 2)==1:
            scale_sched = scale_sched + 2**stage
        # scale at Stage 0
        if stage==0:
            scale_sched = scale_sched + 2**stage
        if stage==2:
            scale_sched = scale_sched + 2**stage
    if not(dut.g_do_fft.value):
        print("In IFFT mode we can only use scalescheules that are 12 bits.  masking off upper bits!")
        scale_sched = scale_sched & 0xFFF

    d_indices = np.arange(0,packets_to_send*(2**fftsize_log2))
    # Generate a near full scale cw with 12-bits
    data1 = 500*np.exp(1.0j * 2*np.pi * d_indices*(250e6/8e9))
    data2 = 100*np.exp(1.0j * 2*np.pi * d_indices*(-400e6/8e9))
    noise = np.random.normal(0, 5.5, size=(data1.shape[0]))
    data = data1 + data2 + noise
    dataround = roundsat(data,1,int(dut.g_input_width.value),0,1,1,1)

    matdict = {}
    matdict['vhdl_cdata'] = dataround
    matdict['float_data'] = data
    io.savemat(output_file_path('fft_testin.mat'), matdict)
    
    sink_task = cocotb.start_soon(check_fft_data(dut,axis_sink,packets_to_send-3,dataround,scale_sched)) # pyright: ignore[reportAttributeAccessIssue]
    datagen_result=await gen_fft_input_data(dut,axis_source,packets_to_send,scale_sched,dataround)
    sink_result=await with_timeout(trigger=sink_task,timeout_time=100000,timeout_unit='ns')


    dut._log.info(f"Sent {datagen_result} packets Received {sink_result} Packets Successfully")       
    cocotb.pass_test("Test passed.")

# The default expect errors configures to wait for Lane Lock and also to expect a CRC error on first check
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
packets_to_send =8
parameterize_test(fft_message_test,"FFTNoWait",packets_to_send,None,None)
parameterize_test(fft_message_test,"FFTPauseInput16",packets_to_send,cycle_pause_16,None)

# the fft doesn't really support full axi, if you end up with tready='0', the output axi buffer will, eventually, over flow.
#parameterize_test(fft_message_test,"FFTPauseOutput16",packets_to_send,None,cycle_pause_16)
parameterize_test(fft_message_test,"FFTPauseInputEveryOther",packets_to_send,cycle_pause_everyother,None)
#parameterize_test(fft_message_test,"FFTPauseoutputEveryOther",packets_to_send,None,cycle_pause_everyother)

set_top_level(top_level="math_fft_engine_cocotb_1_0", top_level_type="entity", top_level_library="siriushdl")


