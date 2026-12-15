#################################################################################
## NRAO ngVLA
#################################################################################
## cocotb + VUnit Testbench setup script for dbe_subband_generator_nco_1_0
#################################################################################
## Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
## Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
#################################################################################
import cocotb
from vcst.utils import set_top_level,parameterize_test
from cocotb.triggers import Timer,FallingEdge,RisingEdge
from cocotbext.axi import AxiStreamBus,AxiStreamSource,AxiStreamSink
from sirius_python.sirius_hdl_coco_helpers_1_0 import sg_sched_params,sg_sched_subband_config
from sirius_python.cocotb_subband_generator_helpers import gen_header_word
from sirius_python.dbe_subband_generator_nco_model_1_0 import DbeSubbandGeneratorNco

import numpy as np
import math
import random
import logging
import itertools
import copy
import os

C_TB_PROC_GEN = 2
C_TB_PROC_ANA = 3
#############################################
# Helper Functions
#############################################
def cycle_pause_500_msps():
  return itertools.cycle([0,0,0,0,
                          0,0,0,0,
                          0,0,0,0,
                          0,0,0,0])

def cycle_pause_250_msps():
  return itertools.cycle([0,1,0,1,
                          0,1,0,1,
                          0,1,0,1,
                          0,1,0,1])

def cycle_pause_125_msps():
  return itertools.cycle([0,1,1,1,
                          0,1,1,1,
                          0,1,1,1,
                          0,1,1,1])

def cycle_pause_random():
  randIdle = [1] * 16
  while all(idle==1 for idle in randIdle):
    randIdle = [random.randint(0,1) for idle in range(len(randIdle))]

  return itertools.cycle(randIdle)
                         

#############################################
# Sequencing
#############################################

# Function to wait for reset to finish before doing anything
async def wait_reset_done(dut):
  await RisingEdge(dut.dsp_clk_srst)
  await FallingEdge(dut.dsp_clk_srst)

# Function to wait for the analyzer to be started
async def ana_start_proc_flag(dut):
  await RisingEdge(dut.process_flags[C_TB_PROC_ANA].start)

# Function to wait for the generator to be started
async def gen_start_proc_flag(dut):
  await RisingEdge(dut.process_flags[C_TB_PROC_GEN].start)

# Function to wait for the tb_init_done signal to be asserted
async def tb_init_done(dut):
  await RisingEdge(dut.o_init_done)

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

#############################################
# Data Gen
#############################################
def validateConfig(nco, streamConfig, testDataConfig):
  # Validate Post IFFT Decimation Rate
  for stream in range(testDataConfig["numStreams"]):
    postIfftDecim = streamConfig.subbandconfig_ifft[0][0].postifftdecimation[stream]
    if(postIfftDecim!=C_NCOPOSTIFFTDECIM_500_MSPS and
       postIfftDecim!=C_NCOPOSTIFFTDECIM_250_MSPS and
       postIfftDecim!=C_NCOPOSTIFFTDECIM_125_MSPS):
      assert False, f"Stream Config error: Post IFFT Decimation of {postIfftDecim} not supported."

    # Make sure dither is a power-of-2 to align with the coding of the dithering function of the NCO
    # Dither logic uses a one-hot encoding wherein:
    #   2^ditherSetting[0]=1 dither bits enabled OR
    #   2^ditherSetting[1]=2 dither bits enabled OR
    #   2^ditherSetting[7]=8 dither bits enabled
    ditherSetting = streamConfig.subbandconfig_ifft[0][0].nco_dither[stream]
    if(ditherSetting!=0): 
      assert (ditherSetting == 2**math.ceil(math.log2(ditherSetting))), f"Unsupported dither setting {ditherSetting}; must be power-of-2"

    # Validate requested amplitude can actually be represented
    complexScalar = testDataConfig["amplitude"][stream]
    bitsPerIQ = nco.bitsPerIQ
    rangeLow  = -1*(2**(bitsPerIQ-1))
    rangeHigh = (2**(bitsPerIQ-1)-1)
    if(np.real(complexScalar) > rangeHigh or np.real(complexScalar)<rangeLow or
       np.imag(complexScalar) > rangeHigh or np.imag(complexScalar)<rangeLow):
      assert False, f"Test config error: scalar of {complexScalar} outside of range {rangeLow} to {rangeHigh} support by {bitsPerIQ}-bit IQ samples."

  # Validate data type is actually implemented
  if(testDataConfig["genDataType"]!="scalar" and 
     testDataConfig["genDataType"]!="sinusoid"):
    assert False, f"Test config error: only \"scalar\" and \"sinusoid\" genDataType implemented"

def gen_scalar_test_data(numOutputSamples, testDataConfig, streamSelect):
  return np.ones(numOutputSamples, np.complex128) * testDataConfig["amplitude"][streamSelect]

def gen_sinusoid_test_data(nco, numOutputSamples, testDataConfig, streamSelect):
  complexScalar = testDataConfig["amplitude"][streamSelect]
  phaseInit     = testDataConfig["phase"][streamSelect]
  phaseInc      = testDataConfig["frequency"][streamSelect]

  (cosineData, sineData) = nco._get_nco_sinusoids_output(numOutputSamples, phaseInit, phaseInc, ditherEnBits=0)
  cosineScaled = cosineData * np.real(complexScalar) / (2**bitsPerIQ)
  sineScaled   = sineData * np.imag(complexScalar) / (2**bitsPerIQ)

  complexData = np.array([(int(real) + 1j*int(imag)) for real,imag in zip(cosineScaled, sineScaled)])
  return complexData

def get_test_data(nco, numOutputSamples, testDataConfig, streamSelect):
  if(testDataConfig["genDataType"]=="scalar"):
    genData = gen_scalar_test_data(streamConfig, testDataConfig, streamSelect)

  else:
    genData = gen_sinusoid_test_data(nco, numOutputSamples, testDataConfig, streamSelect)

  return genData
  
# Sample counts are measured in integer quantities in this test bench
# but need to be formatted according to the real format which changes based on postIfftDecim
def to_sample_number(sampleCount, postIfftDecim):
  if(postIfftDecim==C_NCOPOSTIFFTDECIM_500_MSPS):
    sampleNumber = sampleCount << 4
  elif(postIfftDecim==C_NCOPOSTIFFTDECIM_250_MSPS):
    sampleNumber = sampleCount << 5
  elif(postIfftDecim==C_NCOPOSTIFFTDECIM_125_MSPS):
    sampleNumber = sampleCount << 6
  else:
    assert False, f"Test config error; postIfftDecim={postIfftDecim} not supported."
  return sampleNumber

# Generates a header to be used for AXI messages
# At this stage of the IFFT processor, the header should value shouldn't be changing between input and output
def gen_axi_header(streamConfig:sg_sched_params, testDataConfig, input_packet, sample_count_int, streamSelect):
  # Vary cc_flag and link_valid based on input_packet (?)
  cc_flag=1
  if input_packet>20:
      cc_flag=0

  link_valid=0
  if input_packet>25:
      link_valid=1

  # Setup control info from the config
  bnk_id = 0
  sinkid = 0

  # Sample counts are measured in integer quantities in this test bench
  # but need to be formatted according to the real format which changes based on postIfftDecim
  postIfftDecim = streamConfig.subbandconfig_ifft[bnk_id][sinkid].postifftdecimation[streamSelect]
  sampleNumber = to_sample_number(sample_count_int, postIfftDecim)

  header = gen_header_word(sample_count=sampleNumber,
                           samples_per_packet=2**(streamConfig.subbandconfig_ifft[bnk_id][sinkid].ifft_size[streamSelect]),
                           fft_scale_schedule=0,
                           link_valid=link_valid,
                           cc_flag=cc_flag,
                           stream_number=3735928559,
                           ifft_scale_sched=streamConfig.subbandconfig_ifft[bnk_id][sinkid].ifft_scale_sched[streamSelect],
                           ifft_size=streamConfig.subbandconfig_ifft[bnk_id][sinkid].ifft_size[streamSelect],
                           postifft_gain=streamConfig.subbandconfig_ifft[bnk_id][sinkid].postifftgain[streamSelect],
                           nco_freq=streamConfig.subbandconfig_ifft[bnk_id][sinkid].ncofreq[streamSelect],
                           nco_phase=streamConfig.subbandconfig_ifft[bnk_id][sinkid].ncophase[streamSelect],
                           nco_dither=streamConfig.subbandconfig_ifft[bnk_id][sinkid].nco_dither[streamSelect],
                           subband_center=streamConfig.subbandconfig_ifft[bnk_id][sinkid].subband_center[streamSelect],
                           subband_overlap=streamConfig.subbandconfig_ifft[bnk_id][sinkid].subband_overlap[streamSelect],
                           final_gain=streamConfig.subbandconfig_ifft[bnk_id][sinkid].outputgain[streamSelect],
                           postifftdec=postIfftDecim,
                           ethquantise=streamConfig.subbandconfig_ifft[bnk_id][sinkid].ethquantize[streamSelect])
  return header

# Function to transmit AXI messages using provided data
async def axi_message_tx(dut, axis_source, nco, streamConfig:sg_sched_params, testDataConfig, txData, streamSelect):
  # Setup control info from the config
  #packets_to_sim    = streamConfig.packets_to_sim
  input_packet_size = streamConfig.packet_size
  samples_per_dword = streamConfig.samples_per_dword 
  link_valid = 0
  cc_flag = 1
  bnk_id = 0
  sinkid = 0
  sbidx = 0
  din_width = 18
  initCount     = streamConfig.init_sample_count
  txSampleCount = streamConfig.init_sample_count

  txData_itemp = np.real(txData)
  txData_itemp = np.where(txData_itemp<0,txData_itemp+(2**din_width),txData_itemp)

  txData_qtemp = np.imag(txData)
  txData_qtemp = np.where(txData_qtemp<0,txData_qtemp+(2**din_width),txData_qtemp)

  # Generate all of the requested AXI messages
  dstart= 0
  dend = dstart+input_packet_size*samples_per_dword
  for input_packet in range(1):
    parsed_data_itemp = txData_itemp[dstart:dend]
    parsed_data_qtemp = txData_qtemp[dstart:dend]
    
    initCount = txSampleCount
    for widx in range(input_packet_size+2):
        if widx==0:
            header = gen_axi_header(streamConfig, testDataConfig, input_packet, initCount, streamSelect)
            dut._log.info(f"Sending Header {header:#x} = {header}")
            dword=(header.to_bytes(((samples_per_dword*36)//8),'little'))
        elif widx==input_packet_size+1:
            #Trailer word
            word_to_send = 0
            dword = dword + (word_to_send.to_bytes(((samples_per_dword*36)//8),'little')) # type: ignore
        else:
            # Data word
            word_to_send = 0
            for sidx in range(samples_per_dword):
                datai = int(parsed_data_itemp[(txSampleCount-initCount)+sidx].astype(int))
                dataq = int(parsed_data_qtemp[(txSampleCount-initCount)+sidx].astype(int))
                data_to_send = (datai<<18) + (dataq)
                word_to_send = word_to_send + (data_to_send<<(sidx*36))
            dword = dword + word_to_send.to_bytes(((samples_per_dword*36)//8),'little') # type: ignore
            txSampleCount += samples_per_dword

    await axis_source.send(dword) # type: ignore
    await axis_source.wait()

    for waitidx in range(24): # 24clocks between packets should create darn near 8GSPS*1.3333 = 10.667GSPS at 700MHz.
        await RisingEdge(dut.dsp_clk)

    dstart = dend
    dend = dstart+input_packet_size*samples_per_dword

  # Get necessary settings to generate expected output data based on provided input data
  decimSetting = streamConfig.subbandconfig_ifft[0][0].postifftdecimation[streamSelect]
  ditherSetting = streamConfig.subbandconfig_ifft[0][0].nco_dither[streamSelect]
  phaseInit = streamConfig.subbandconfig_ifft[0][0].ncophase[streamSelect]
  phaseInc = streamConfig.subbandconfig_ifft[0][0].ncofreq[streamSelect]
  sampleNumber = to_sample_number(streamConfig.init_sample_count, decimSetting)

  (expectedRxData, expectedRxSinusoids) = nco.run(txData, decimSetting, ditherSetting, phaseInit, phaseInc, sampleNumber)
  dut._log.info(f"Current LFSR States: {nco.currentLfsrState}")
  return (expectedRxData, expectedRxSinusoids)

async def axi_tx_all_streams(dut, axis_source, idleInserter, nco, streamConfig:sg_sched_params, testDataConfig, data_to_send):
  # Setup control info from the config
  input_packet_size = streamConfig.packet_size
  samples_per_dword = streamConfig.samples_per_dword 

  dstart= 0
  dend = dstart+input_packet_size*samples_per_dword
  (numStreams, streamLength) = data_to_send.shape
  packetsPerStream = streamConfig.packets_to_sim // numStreams
  expectedRxData = np.zeros(data_to_send.shape, dtype=np.complex128)
  expectedRxSinusoids = np.zeros(data_to_send.shape, dtype=np.complex128)
  dut._log.info(f"Initial LFSR States: {nco.currentLfsrState}")
  for packet in range(packetsPerStream):
    for stream in range(numStreams):
      # Control flow of source to DUT
      # Get the next segment of data to TX
      axis_source.set_pause_generator(idleInserter[stream]())
      next_data = data_to_send[stream][dstart:dend]
      (expectedRxData[stream][dstart:dend], expectedRxSinusoids[stream][dstart:dend]) = await axi_message_tx(dut, axis_source, nco, streamConfig, testDataConfig, next_data, stream)
    
    # Update for the next round of data
    streamConfig.init_sample_count = dend
    dstart = dend
    dend = dstart+input_packet_size*samples_per_dword

  return (expectedRxData, expectedRxSinusoids)


#############################################
# Data Ana
#############################################

# Function to receive AXI messages from NCO
# Pre-checks validity of message header/trailer
# Defers assessment of NCO data output to a different function
async def axi_message_rx(dut, axis_sink, streamConfig:sg_sched_params, streamSelect):
  dut._log.info("Waiting to receive AXI messages...")
  bytes_per_word = (streamConfig.samples_per_dword * 36)//8
  dout_width = 18
  sampMask = 2**dout_width - 1
  rxSampleCount = streamConfig.init_sample_count

  rxData = np.zeros(1 * streamConfig.packet_size * streamConfig.samples_per_dword, np.complex128)
  rxDataIndex = 0
  for outputPacket in range(1):
    frame=await axis_sink.recv()

    message = frame.tdata

    #########################
    # Check Message Length
    #########################
    expected_message_length = bytes_per_word*(2+streamConfig.packet_size)
    assert len(message)==expected_message_length, f" Packet {outputPacket} had unexpected length; Expected {expected_message_length} but received {len(message)}"

    #########################
    # Check Message Header
    #########################
    expected_header_int = gen_axi_header(streamConfig, testDataConfig, outputPacket, rxSampleCount, streamSelect)
    expected_header_bytes = expected_header_int.to_bytes(bytes_per_word,'little')

    rcved_header = message[0:bytes_per_word]
    rcved_header_int = int.from_bytes(rcved_header,'little',signed=False)
    assert rcved_header==expected_header_bytes,f"Packet {outputPacket} Header not expected value\n Received {rcved_header_int:#x}\n Expected {expected_header_int:#x}"
    
    #########################
    # Parse Message to get output data
    #########################
    for word in range(streamConfig.packet_size+2):
      expected_word_int:int = 0
      # skip the header word in our indexing.
      if(word==0 or word==(streamConfig.packet_size+2)-1):
        pass
      else:
        hex_to_check = message[(word)*bytes_per_word:(word+1)*bytes_per_word]
        int_to_check = int.from_bytes(hex_to_check,'little',)
        # Parsed the data word
        # Now need to conver the full word to samples
        for sample in range(streamConfig.samples_per_dword):
          # Parse I and Q
          rxI = (int_to_check>>((sample*(dout_width*2))+dout_width))&(sampMask)
          rxQ = (int_to_check>>((sample*(dout_width*2))))&(sampMask)

          # convert back to signed integers
          if rxI >= (2**(dout_width-1)):
            rxI = rxI - (2**dout_width)

          if rxQ >=( 2**(dout_width-1)):
            rxQ = rxQ - (2**dout_width)

          rxData[rxDataIndex]=rxI + 1j*rxQ
          rxDataIndex += 1

    rxSampleCount += streamConfig.packet_size*streamConfig.samples_per_dword

  return rxData

async def axi_rx_all_streams(dut, axis_source, streamConfig:sg_sched_params, numStreams):

  assert (streamConfig.packets_to_check[0] % numStreams == 0), "Test bench must be configured to receive same number of packets per stream."

  # Setup control info from the config
  expectedRxPacketsPerStream = int(streamConfig.packets_to_check[0]/numStreams)
  input_packet_size = streamConfig.packet_size
  samples_per_dword = streamConfig.samples_per_dword 

  numOutputSamples = expectedRxPacketsPerStream * streamConfig.packet_size * streamConfig.samples_per_dword
  rxData = np.zeros((numStreams, numOutputSamples), np.complex128)
  dstart= 0
  dend = dstart+input_packet_size*samples_per_dword
  for packet in range(expectedRxPacketsPerStream):
    for stream in range(numStreams):
      # Get the next segment of RX Data
      nextRxDataSegment = await axi_message_rx(dut, axis_source, streamConfig, stream)
      dut._log.info(f"Recevied NCO Stream {stream} Output Packet {packet+1} of {expectedRxPacketsPerStream}")
      rxData[stream][dstart:dend] = nextRxDataSegment
    
    # Update for the next round of data
    streamConfig.init_sample_count = dend
    dstart = dend
    dend = dstart+input_packet_size*samples_per_dword

  return rxData

def computeAbsoluteComplexError(expectedComplexData, rxComplexData):
  (numStreams, streamLength) = rxComplexData.shape
  errorComplex = np.zeros(rxComplexData.shape, dtype=np.complex128)
  for stream in range(numStreams):
    errorReal = np.array([abs(actualSample - expectedSample) for actualSample, expectedSample in zip(np.real(rxComplexData[stream]), np.real(expectedComplexData[stream]))])
    errorImag = np.array([abs(actualSample - expectedSample) for actualSample, expectedSample in zip(np.imag(rxComplexData[stream]), np.imag(expectedComplexData[stream]))])
    errorComplex[stream] = np.array([(real + 1j*imag) for real,imag in zip(errorReal, errorImag)])
  return errorComplex

# Provide an error threshold to allow small amounts of deviation from the verification model.
# errorThresh is the smallest error that constitutes an error. It should be an integer as the
# error is computed based on integer values of expected outputs from the NCO. errorThresh defaults to 1
# since that is the smallest error possible. Setting the errorThresh above 1 (i.e. errorThresh=2) 
# allows for small differences in math implementations between Python and simulators such as Questa and GHDL.
def evaluateComplexResults(dut, errorDataComplex, errorSinusoidsComplex, errorThresh=1):
  (numStream, samplesPerStream) = errorDataComplex.shape

  # Final pass/fail checks
  realDataWarning = [False] * numStreams
  imagDataWarning = [False] * numStreams
  realSinusoidsWarning = [False] * numStreams
  imagSinusoidsWarning = [False] * numStreams

  realDataError = [False] * numStreams
  imagDataError = [False] * numStreams
  realSinusoidsError = [False] * numStreams
  imagSinusoidsError = [False] * numStreams
  for stream in range(numStreams):
    realDataError[stream] = any(error>=errorThresh for error in np.real(errorDataComplex[stream]))
    imagDataError[stream] = any(error>=errorThresh for error in np.imag(errorDataComplex[stream]))
    realSinusoidsError[stream] = any(error>=errorThresh for error in np.real(errorSinusoidsComplex[stream]))
    imagSinusoidsError[stream] = any(error>=errorThresh for error in np.imag(errorSinusoidsComplex[stream]))

    realDataWarning[stream] = any(error>0 for error in np.real(errorDataComplex[stream]))
    imagDataWarning[stream] = any(error>0 for error in np.imag(errorDataComplex[stream]))
    realSinusoidsWarning[stream] = any(error>0 for error in np.real(errorSinusoidsComplex[stream]))
    imagSinusoidsWarning[stream] = any(error>0 for error in np.imag(errorSinusoidsComplex[stream]))

    if(realDataError[stream] or realDataWarning[stream]):
      dut._log.info(f"Stream {stream} Rx Real Data did not match expectations")
      dut._log.info(f"Stream {stream} Real Rx Data Errors: {sum(1 for e in np.real(errorDataComplex[stream]) if e>0)}")
      dut._log.info(f"Stream {stream} Max Real Rx Data Error: {np.max(np.real(errorDataComplex[stream]))}")

    if(imagDataError[stream] or imagDataWarning[stream]):
      dut._log.info(f"Stream {stream} Rx Imaginary Data did not match expectations")
      dut._log.info(f"Stream {stream} Imag Rx Data Errors: {sum(1 for e in np.imag(errorDataComplex[stream]) if e>0)}")
      dut._log.info(f"Stream {stream} Max Imag Rx Data Errors: {np.max(np.imag(errorDataComplex[stream]))}")

    if(realSinusoidsError[stream] or realSinusoidsWarning[stream]):
      dut._log.info(f"Stream {stream} Rx Cosine Data did not match expectations")
      dut._log.info(f"Stream {stream} Real Rx Sinusoids Errors: {sum(1 for e in np.real(errorSinusoidsComplex[stream]) if e>0)}")
      dut._log.info(f"Stream {stream} Max Real Rx Sinusoids Error: {np.max(np.real(errorSinusoidsComplex[stream]))}")

    if(imagSinusoidsError[stream] or imagSinusoidsWarning[stream]):
      dut._log.info(f"Stream {stream} Rx Sine Data did not match expectations")
      dut._log.info(f"Stream {stream} Imag Rx Sinusoids Errors: {sum(1 for e in np.imag(errorSinusoidsComplex[stream]) if e>0)}")
      dut._log.info(f"Stream {stream} Max Imag Rx Sinusoids Errors: {np.max(np.imag(errorSinusoidsComplex[stream]))}")

  # Only issue a warning if errorThresh!=1 since a warning==error for errorThresh==1
  warning = ((any(realDataWarning) or any(imagDataWarning) or any(realSinusoidsWarning) or any(imagSinusoidsWarning)) and errorThresh!=1)
  error   = (any(realDataError) or any(imagDataError) or any(realSinusoidsError) or any(imagSinusoidsError))

  if(warning or error):
    dut._log.info(f"streamConfig.subbandconfig_ifft[0][0].ncofreq={streamConfig.subbandconfig_ifft[0][0].ncofreq}")
    dut._log.info(f"streamConfig.subbandconfig_ifft[0][0].ncophase={streamConfig.subbandconfig_ifft[0][0].ncophase}")
    dut._log.info(f"streamConfig.subbandconfig_ifft[0][0].nco_dither={streamConfig.subbandconfig_ifft[0][0].nco_dither}")
    dut._log.info(f"streamConfig.subbandconfig_ifft[0][0].postifftdecimation={streamConfig.subbandconfig_ifft[0][0].postifftdecimation}")
    dut._log.info(f"testDataConfig={testDataConfig}")

 
  if(warning):
    dut._log.warning(f"Non-zero error detected but errorThresh={errorThresh}")

  if(error):
    assert False, "Error Detected!"

#############################################
# Test Definition
#############################################
async def dbe_subband_generator_nco_scaled_sine_test(dut,
                                                     nco,
                                                     streamConfig:sg_sched_params,
                                                     testDataConfig,
                                                     idle_inserter=None,
                                                     debug=False):
    
  # Make sure a valid config was provided
  validateConfig(nco, streamConfig, testDataConfig)

  ###########################
  # Setup AXI-S Source/Sink
  ###########################
  axis_source = AxiStreamSource(bus=AxiStreamBus.from_prefix(entity=dut, prefix="input_message"), clock=dut.dsp_clk)
  axis_source.log.setLevel(logging.WARN)

  axis_data_sink     = AxiStreamSink(bus=AxiStreamBus.from_prefix(entity=dut, prefix="output_message"),clock=dut.dsp_clk)
  axis_data_sink.log.setLevel(logging.WARN)

  axis_sinusoids_sink = AxiStreamSink(bus=AxiStreamBus.from_prefix(entity=dut, prefix="output_sinusoids"),clock=dut.dsp_clk)
  axis_sinusoids_sink.log.setLevel(logging.WARN)

  ###########################
  # Testbench sequencing
  ###########################
  #dut._log.info("Waiting for reset to release.")
  #await wait_reset_done(dut)
  #dut._log.info("Reset released.")

  #dut._log.info("Waiting for Analyzer to start.")
  #cocotb.start_soon(ana_start_proc_flag(dut)) # Queue up this async function to monitor for ana start at the same time as gen start

  #dut._log.info("Waiting for Generator to start.")
  #await gen_start_proc_flag(dut)

  #dut._log.info("Analyzer started; awaiting data.")
  #dut._log.info("Generator started; sending data.")

  dut._log.info("Waiting for Testbench to init")
  await tb_init_done(dut)
  await tb_load_roms(dut, nco)
  dut._log.info("Starting Generator and Analyzer")

  ###########################
  # Start Generator/Analyzer
  ###########################
  numStreams = testDataConfig["numStreams"]

  totalSamples = streamConfig.packets_to_sim * streamConfig.packet_size * streamConfig.samples_per_dword
  samplesPerStream = totalSamples // numStreams
  txData = np.zeros((numStreams, samplesPerStream), np.complex128)
  for stream in range(numStreams):
    #postIfftDecim = streamConfig.subbandconfig_ifft[0][0].postifftdecimation[stream]
    #genFreqKHz = 0
    #if(postIfftDecim==C_NCOPOSTIFFTDECIM_500_MSPS):
    #  genFreqKHz = testDataConfig["frequency"][stream] * nco.getMinPhaseInc(500E6) / 1.0E3
    #elif(postIfftDecim==C_NCOPOSTIFFTDECIM_250_MSPS):
    #  genFreqKHz = testDataConfig["frequency"][stream] * nco.getMinPhaseInc(250E6) / 1.0E3
    #elif(postIfftDecim==C_NCOPOSTIFFTDECIM_125_MSPS):
    #  genFreqKHz = testDataConfig["frequency"][stream] * nco.getMinPhaseInc(125E6) / 1.0E3
    #dut._log.info(f"Generating {testDataConfig["genDataType"]} input data with amplitude {testDataConfig["amplitude"][stream]} and frequency {genFreqKHz} kHz")
    # Provide a copy of the NCO when generating test data
    # This function uses the NCO's sinusoid outputs to generate test data for inputs
    # In doing so, the NCO's LFSRs run which offsets their initial states
    # Providing a copy isolates the real NCO's state from the version used to create test data
    txData[stream] = get_test_data(copy.deepcopy(nco), samplesPerStream, testDataConfig, stream)

  # Run the TX/RX tasks concurrently
  rxDataTask = cocotb.start_soon(axi_rx_all_streams(dut, axis_data_sink, copy.deepcopy(streamConfig), testDataConfig["numStreams"]))
  rxSinusoidsTask = cocotb.start_soon(axi_rx_all_streams(dut, axis_sinusoids_sink, copy.deepcopy(streamConfig), testDataConfig["numStreams"]))
  (expectedRxData, expectedRxSinusoids) = await axi_tx_all_streams(dut, axis_source, idleInserter, nco, copy.deepcopy(streamConfig), testDataConfig, txData)
  rxData = await rxDataTask
  rxSinusoids = await rxSinusoidsTask

  # Evaluate Output
  errorDataComplex = computeAbsoluteComplexError(expectedRxData, rxData)
  errorSinusoidsComplex = computeAbsoluteComplexError(expectedRxSinusoids, rxSinusoids)

  #####################################################################
  ## Optionally debug
  #####################################################################
  if(debug):
    # Save off more conveniently for plotting with matplotlib
    np.save("nco_txData.npy", txData)
    np.save("nco_expectedRxSinusoids.npy", expectedRxSinusoids)
    np.save("nco_expectedRxData.npy", expectedRxData)
    np.save("nco_rxData.npy", rxData)
    np.save("nco_rxData_error.npy", errorDataComplex)
    np.save("nco_rxSinusoids.npy", rxSinusoids)
    np.save("nco_rxSinusoids_error.npy", errorSinusoidsComplex)

  errorThresh=1
  evaluateComplexResults(dut, errorDataComplex, errorSinusoidsComplex, errorThresh)

  # End the test on a timer. The receive tasks finish on a clock edge, and GHDL ignores the
  # request to finish the simulation when cocotb makes it from a value change callback: the
  # simulation then runs forever after the test has passed.
  await Timer(1, unit="ns")

#########################################
# Define Test
#########################################
#####################
# Define Parameters
#####################
# Info about incoming packets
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
nco = DbeSubbandGeneratorNco(samplesPerWord, bitsPerIQ, phaseAccumBits, lutTableDepthLog, ditherScalarLog, ditherPrngMaxPhaseBits, hdlFullCosineLut=None, hdlFullSineLut=None)

#####################
# Specify Streams
#####################
numStreams = 4
packetsPerStream = 512

# Pre-calculate some targets for the streams
# Notes on subband_configifft0 parameters:
#   postiffdecimation: Defines how many samples to keep
#     - 0 = No decimation (500 MSPS)
#     - 1 = Decimate by 2 (250 MSPS)
#     - 2 = Reserved
#     - 3 = Decimate by 4 (125 MSPS)
C_NCOPOSTIFFTDECIM_500_MSPS = 0
C_NCOPOSTIFFTDECIM_250_MSPS = 1
C_NCOPOSTIFFTDECIM_125_MSPS = 3

#   ncofreq: This is a 36-bit number where LSB = 2*pi/2**36 increment in the phase
#
#     - Since the NCO operates post-decimation, the ncofreq (phase increment) must be
#       adjusted to maintain a fixed NCO frequency since the time elapsed between samples changes 
#     
#       @ 500 MSPS samples arrive 2 ns apart:
#         ncofreq = 0x000000001 --> ~ 7.28 mHz
#         ncofreq = 0x000400000 --> ~30.52 kHz
#
#       @ 250 MSPS samples arrive 4 ns apart:
#         ncofreq = 0x000000001 -->  ~3.64 mHz

#       @ 125 MSPS samples arrive 8 ns apart:
#         ncofreq = 0x000000001 --> ~1.82 mHz
#
#     - An output frequency of ~30.52 kHz will walk the sine LUT.
#       At this frequency every sample increments the phase just enough to read out the contents of the sine ROM
#       Anything less than this frequency duplicates some values from the sine ROM
#       Anything more than this frequency skips some values from the sine ROM
#       This is useful from a debug perspective but not necessarily from a test perspective

# Set some bounds on the random frequencies used for testing.
# This helps test more outputs of the sine LUT and aligns with the application.
# Per draft memo on Spectral Dynamic Range, the LO Offset range is ~2.14 MHz centered on the LO frequency.
# Test a larger range than this for now; adjust range as LO Offsets are solidified.
# These constants set the positive range but negative range is included automatically via nco model random function.
# E.g. a min test frequency of 500 Hz and a max test frequency of 2MHz
# sets the test ranges from -2MHz to -500 Hz and 500 Hz to 2 MHz.
C_NCO_MAX_TEST_FREQ_HZ = 2E6
C_NCO_MIN_TEST_FREQ_HZ = 500

# Generate random frequencies to test with
C_NCOFREQ_RAND0_500_MSPS = nco.getRandomPhaseInc(C_NCO_MIN_TEST_FREQ_HZ, C_NCO_MAX_TEST_FREQ_HZ, 500E6)
C_NCOFREQ_RAND0_250_MSPS = nco.getRandomPhaseInc(C_NCO_MIN_TEST_FREQ_HZ, C_NCO_MAX_TEST_FREQ_HZ, 250E6)
C_NCOFREQ_RAND1_250_MSPS = nco.getRandomPhaseInc(C_NCO_MIN_TEST_FREQ_HZ, C_NCO_MAX_TEST_FREQ_HZ, 250E6)
C_NCOFREQ_RAND0_125_MSPS = nco.getRandomPhaseInc(C_NCO_MIN_TEST_FREQ_HZ, C_NCO_MAX_TEST_FREQ_HZ, 125E6)


#   ncophase: This is a 36-bit number where LSB = 2*pi/2**36
#             E.g. pi/2  = 2**36/4
#                  pi    = 2**36/2
#                  3pi/2 = 3*2**36/4

# Generate random phases to test with
C_NCOINITPHASE_RAND0 = nco.getRandomPhase(0.0, 2.0*math.pi)
C_NCOINITPHASE_RAND1 = nco.getRandomPhase(0.0, 2.0*math.pi)
C_NCOINITPHASE_RAND2 = nco.getRandomPhase(0.0, 2.0*math.pi)
C_NCOINITPHASE_RAND3 = nco.getRandomPhase(0.0, 2.0*math.pi)

subband_configifft0 = sg_sched_subband_config(stream_num=[0x0,0x4,0x8,0xc],
                                              ifft_scale_sched=[0xde,0xad,0xbe,0xef],
                                              ifft_size=[9,9,9,9],
                                              postifftgain=[65536,32768,16384,8192],
                                              ncofreq=[C_NCOFREQ_RAND0_500_MSPS, C_NCOFREQ_RAND0_250_MSPS, C_NCOFREQ_RAND0_125_MSPS, C_NCOFREQ_RAND1_250_MSPS],
                                              ncophase=[C_NCOINITPHASE_RAND0, C_NCOINITPHASE_RAND1, C_NCOINITPHASE_RAND2, C_NCOINITPHASE_RAND3],
                                              nco_dither=[0x00,0x04,0x10,0x80],
                                              subband_center=[1000,1900,2800,3700],
                                              subband_overlap=[7168,7168,7168,7168],
                                              outputgain=[65536,32768,16384,8192],
                                              postifftdecimation=[C_NCOPOSTIFFTDECIM_500_MSPS, C_NCOPOSTIFFTDECIM_250_MSPS, C_NCOPOSTIFFTDECIM_125_MSPS, C_NCOPOSTIFFTDECIM_250_MSPS],
                                              ethquantize=[0,1,2,3])

# Only need one IFFT to test the NCO
subbandconfig_ifft_nco =[[subband_configifft0]]

streamConfig = sg_sched_params(packets_to_sim=numStreams * packetsPerStream,
                               packets_to_check=[numStreams * packetsPerStream],
                               init_sample_count=0,
                               bank_timeswap=[0], # Unused by NCO
                               bank_id=[0], # Unused by NCO
                               subbandconfig_ifft=subbandconfig_ifft_nco,
                               samples_per_dword=samplesPerWord,
                               packet_size=samplesPerPacket)


#####################
# Speicfy Test Data
#####################
testDataConfig = {}
testDataConfig["genDataType"] = "sinusoid"

# Stream 0 - 3:
#   - Varying parameters such as frequency, initial phase, decimation rate, dithering, etc.
#   - Sinusoid input data of random amplitudes
testDataConfig["numStreams"] = numStreams
testDataConfig["amplitude"] = [0] * numStreams
for stream in range(numStreams):
  # Randomly select sum of squares at add to 1 to scale input data
  a_squared = random.random()
  b_squared = 1.0 - a_squared
  real = int(math.sqrt(a_squared) * (2**(bitsPerIQ-1)-1))
  imag = int(math.sqrt(b_squared) * (2**(bitsPerIQ-1)-1))
  testDataConfig["amplitude"][stream] = (real + 1j*imag)

C_STREAM0_FREQ = nco.getRandomPhaseInc(C_NCO_MIN_TEST_FREQ_HZ, C_NCO_MAX_TEST_FREQ_HZ, 500E6)
C_STREAM1_FREQ = nco.getRandomPhaseInc(C_NCO_MIN_TEST_FREQ_HZ, C_NCO_MAX_TEST_FREQ_HZ, 250E6)
C_STREAM2_FREQ = nco.getRandomPhaseInc(C_NCO_MIN_TEST_FREQ_HZ, C_NCO_MAX_TEST_FREQ_HZ, 250E6)
C_STREAM3_FREQ = nco.getRandomPhaseInc(C_NCO_MIN_TEST_FREQ_HZ, C_NCO_MAX_TEST_FREQ_HZ, 125E6)
testDataConfig["frequency"] = [C_STREAM0_FREQ, C_STREAM1_FREQ, C_STREAM2_FREQ, C_STREAM3_FREQ]

C_STREAM0_PHASE = nco.getRandomPhase(0.0, 2.0*math.pi)
C_STREAM1_PHASE = nco.getRandomPhase(0.0, 2.0*math.pi)
C_STREAM2_PHASE = nco.getRandomPhase(0.0, 2.0*math.pi)
C_STREAM3_PHASE = nco.getRandomPhase(0.0, 2.0*math.pi)
testDataConfig["phase"] = [C_STREAM0_PHASE, C_STREAM1_PHASE, C_STREAM2_PHASE, C_STREAM3_PHASE]

idleInserter = [cycle_pause_500_msps, cycle_pause_250_msps, cycle_pause_125_msps, cycle_pause_random]

#####################
# Setup Test
#####################
logging.basicConfig(level=logging.WARN)
parameterize_test(dbe_subband_generator_nco_scaled_sine_test, f"NCOScaledSinesStreams", nco, streamConfig, testDataConfig, idleInserter, True)
set_top_level(top_level="dbe_subband_generator_nco_cocotb_1_0", top_level_type="entity", top_level_library="siriushdl")
