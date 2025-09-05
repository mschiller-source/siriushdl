##################################################################################
#
##################################################################################
# Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
# Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
##################################################################################
import cocotb, logging, random, copy
from vcst.utils import set_top_level,parameterize_test
from cocotb.result import TestSuccess, TestFailure
from cocotb.triggers import Edge
from cocotbext.axi import AxiLiteBus, AxiLiteMaster
from sirius_hdl_coco_helpers_1_0 import reset_dut, write_axi_int, read_axi_int
from dbe_ip_utils.driver_utils.object_logging import LoggedObjectManager, LoggedObject
from dbe_ip_utils.sessions.cocotb_sessions import CocotbAxiLiteSession
from dbe_ip_utils.fpgas.cocotb_fpga import CocotbCoreInterface
from dbe_ip_utils.cores.output_packetizer import *
from sirius_mmap import dbe_output_packetizer_consts as gen_mm
from dbe_ip_utils.cores.switch import *
from sirius_mmap import dbe_switch_consts as switch_mm
from cocotb_datapath_models import *

    
#############################################
# Sequencing
#############################################
# Function to quickly drive all signals cocotb is responsible for at the start of the test
async def initTbSignals(dut):
  dut.i_aximm_config_done.value      = 0

  dut.i_sop_seg_mode.value           = 0
  dut.i_err_inject_mode.value        = 0
  dut.i_frame_len_min.value          = 0
  dut.i_frame_len_max.value          = 0

  dut.i_gen0_tx_pkts.value           = 0
  dut.i_gen0_tx_rate_gbps.value      = 0
  dut.i_gen0_tx_err_inject_cnt.value = 0

  dut.i_gen1_tx_pkts.value           = 0
  dut.i_gen1_tx_rate_gbps.value      = 0
  dut.i_gen1_tx_err_inject_cnt.value = 0

  dut.i_gen2_tx_pkts.value           = 0
  dut.i_gen2_tx_rate_gbps.value      = 0
  dut.i_gen2_tx_err_inject_cnt.value = 0

  dut.i_gen3_tx_pkts.value           = 0
  dut.i_gen3_tx_rate_gbps.value      = 0
  dut.i_gen3_tx_err_inject_cnt.value = 0

  dut.i_ana0_rx_pkts.value           = 0
  dut.i_ana1_rx_pkts.value           = 0
  dut.i_ana2_rx_pkts.value           = 0
  dut.i_ana3_rx_pkts.value           = 0

# Function to declare that config via AXIMM is not done
async def configDone(dut, done:bool):
  if(done):
    dut.i_aximm_config_done.value = 1
  else:
    dut.i_aximm_config_done.value = 0

# Function to wait for the tb o_init_done signal to be asserted
async def tbInitDone(dut):
  while (dut.o_init_done.value!=1):
    await Edge(dut.o_init_done)

# Function to wait for the tb o_test_done signal to be asserted
async def tbTestDone(dut):
  while (dut.o_test_done.value!=1):
    await Edge(dut.o_test_done)

#############################################
# Expectation Models
#############################################
def aggregateStreamStats(stats:dict[StreamStats], clockRateMHz:float)->StreamStats:
  # Aggregate results from the generator to compare against the DBE Switch stats
  aggregateStats = StreamStats(streamId=-1, clockRateMHz=clockRateMHz)
  for streamId in stats:
    # Assign any valid timestamp on the first packet
    if(aggregateStats.pkts==0):
      aggregateStats.firstPacketTimestamp = stats[streamId].firstPacketTimestamp

    aggregateStats.pkts  += stats[streamId].pkts
    aggregateStats.bytes += stats[streamId].bytes

    if(stats[streamId].pktSizeMin<aggregateStats.pktSizeMin):
      aggregateStats.pktSizeMin = stats[streamId].pktSizeMin

    if(stats[streamId].pktSizeMax>aggregateStats.pktSizeMax):
      aggregateStats.pktSizeMax = stats[streamId].pktSizeMax

    # The smallest timestamp is the one transmitted first
    if(stats[streamId].firstPacketTimestamp<aggregateStats.firstPacketTimestamp):
      aggregateStats.firstPacketTimestamp = stats[streamId].firstPacketTimestamp

    # The largest timestamp is the one transmitted last
    if(stats[streamId].lastPacketTimestamp>aggregateStats.lastPacketTimestamp):
      aggregateStats.lastPacketTimestamp = stats[streamId].lastPacketTimestamp
  return aggregateStats

# Each ingress port of the DBE switch has a packet generator attached to it.
# The DBE switch is configured to forward streams to some number of egress ports either explicitly or implicitly (broadcast/snoop)
# This function determines how the packets presented to the ingress ports are forwarded to egress ports.
def getRxExpectations(dut,
                      gen0StreamStats:dict[StreamStats], gen1StreamStats:dict[StreamStats], gen2StreamStats:dict[StreamStats], gen3StreamStats:dict[StreamStats], 
                      switch:Switch, switchConfig:SwitchConfig)->tuple[StreamStats,...]:

  # The packetizer is connected to ingPortId = 0 for this test
  switchModel = DbeSwitchModel(switchConfig, switch.numIngPorts, switch.numEgrPorts, -1)
  # Use the StreamStats dictionary from the generator to run against Ingress Port 0's Classifier
  interimStreamStats = switchModel.runIngressPort(0, gen0StreamStats)
  interimStreamStats = switchModel.runIngressPort(1, gen1StreamStats)
  interimStreamStats = switchModel.runIngressPort(2, gen2StreamStats)
  interimStreamStats = switchModel.runIngressPort(3, gen3StreamStats)

  ana0StreamStats = switchModel.getEgrPortStats(0, egrClockRateMhz=400.0)
  ana1StreamStats = switchModel.getEgrPortStats(1, egrClockRateMhz=405.0)
  ana2StreamStats = switchModel.getEgrPortStats(2, egrClockRateMhz=410.0)
  ana3StreamStats = switchModel.getEgrPortStats(3, egrClockRateMhz=415.078125)

  return (ana0StreamStats, ana1StreamStats, ana2StreamStats, ana3StreamStats)

# Notify the analyzers how many packets to expect for now.
# Ideally, the analyzers should run for a set amount of time so they don't stop as soon as they get the right answer.
async def prepareTbTxConfig(dut, genTxPkts:int,  minTxRateGbps:float, maxTxRateGbps:float, genTxErrors:int):
  # Config shared amongst the generators
  dut.i_sop_seg_mode.value    = 1 # 1 --> Random SOP location

  if(genTxErrors!=0):
    dut.i_err_inject_mode.value = 2 # 2 --> Explicit error via error/abort port
    dut.i_gen0_tx_err_inject_cnt.value = genTxErrors
    dut.i_gen1_tx_err_inject_cnt.value = genTxErrors
    dut.i_gen2_tx_err_inject_cnt.value = genTxErrors
    dut.i_gen3_tx_err_inject_cnt.value = genTxErrors
  else:
    dut.i_err_inject_mode.value = 0
    dut.i_gen0_tx_err_inject_cnt.value = 0
    dut.i_gen1_tx_err_inject_cnt.value = 0
    dut.i_gen2_tx_err_inject_cnt.value = 0
    dut.i_gen3_tx_err_inject_cnt.value = 0

  dut.i_frame_len_min.value   = 129
  dut.i_frame_len_max.value   = 2000

  dut.i_gen0_tx_pkts.value           = genTxPkts
  dut.i_gen0_tx_rate_gbps.value      = random.uniform(minTxRateGbps, maxTxRateGbps)

  dut.i_gen1_tx_pkts.value           = genTxPkts
  dut.i_gen1_tx_rate_gbps.value      = random.uniform(minTxRateGbps, maxTxRateGbps)

  dut.i_gen2_tx_pkts.value           = genTxPkts
  dut.i_gen2_tx_rate_gbps.value      = random.uniform(minTxRateGbps, maxTxRateGbps)

  dut.i_gen3_tx_pkts.value           = genTxPkts
  dut.i_gen3_tx_rate_gbps.value      = random.uniform(minTxRateGbps, maxTxRateGbps)

# Notify the analyzers how many packets to expect for now.
# Ideally, the analyzers should run for a set amount of time so they don't stop as soon as they get the right answer.
async def prepareTbRxConfig(dut, ana0StreamStats:StreamStats, ana1StreamStats:StreamStats, ana2StreamStats:StreamStats, ana3StreamStats:StreamStats):
  # Drive the expectations
  dut.i_ana0_rx_pkts.value = ana0StreamStats.pkts
  dut.i_ana1_rx_pkts.value = ana1StreamStats.pkts
  dut.i_ana2_rx_pkts.value = ana2StreamStats.pkts
  dut.i_ana3_rx_pkts.value = ana3StreamStats.pkts

#############################################
# Validation
#############################################
# Verify the analyzers stats match expectations
async def checkTestResults(dut, switchPyIf:Switch,
                           gen0StreamStats:dict[StreamStats], gen1StreamStats:dict[StreamStats], gen2StreamStats:dict[StreamStats], gen3StreamStats:dict[StreamStats], 
                           ana0StreamStats:StreamStats, ana1StreamStats:StreamStats, ana2StreamStats:StreamStats, ana3StreamStats:StreamStats):
  error = False
  errorStr = "TB Errors:\n"

  #####################
  # Ingress Port 0
  #####################
  if(switchPyIf.core.ingPorts[0].portStats.getPortPkts() != gen0StreamStats[0].pkts):
    error = True
    errorStr += f"DBE Switch Ingress Port 0 expected {gen0StreamStats[0].pkts} pkts but received {switchPyIf.core.ingPorts[0].portStats.getPortPkts()} pkts instead.\n"

  if(switchPyIf.core.ingPorts[0].portStats.getPortBytes() != gen0StreamStats[0].bytes):
    error = True
    errorStr += f"DBE Switch Ingress Port 0 expected {gen0StreamStats[0].bytes} bytes but received {switchPyIf.core.ingPorts[0].portStats.getPortBytes()} bytes instead.\n"

  #####################
  # Ingress Port 1
  #####################
  if(switchPyIf.core.ingPorts[1].portStats.getPortPkts() != gen1StreamStats[1].pkts):
    error = True
    errorStr += f"DBE Switch Ingress Port 1 expected {gen1StreamStats[1].pkts} pkts but received {switchPyIf.core.ingPorts[1].portStats.getPortPkts()} pkts instead.\n"

  if(switchPyIf.core.ingPorts[1].portStats.getPortBytes() != gen1StreamStats[1].bytes):
    error = True
    errorStr += f"DBE Switch Ingress Port 1 expected {gen1StreamStats[1].bytes} bytes but received {switchPyIf.core.ingPorts[1].portStats.getPortBytes()} bytes instead.\n"

  #####################
  # Ingress Port 2
  #####################
  if(switchPyIf.core.ingPorts[2].portStats.getPortPkts() != gen2StreamStats[2].pkts):
    error = True
    errorStr += f"DBE Switch Ingress Port 2 expected {gen2StreamStats[2].pkts} pkts but received {switchPyIf.core.ingPorts[2].portStats.getPortPkts()} pkts instead.\n"

  if(switchPyIf.core.ingPorts[2].portStats.getPortBytes() != gen2StreamStats[2].bytes):
    error = True
    errorStr += f"DBE Switch Ingress Port 2 expected {gen2StreamStats[2].bytes} bytes but received {switchPyIf.core.ingPorts[2].portStats.getPortBytes()} bytes instead.\n"

  #####################
  # Ingress Port 3
  #####################
  if(switchPyIf.core.ingPorts[3].portStats.getPortPkts() != gen3StreamStats[3].pkts):
    error = True
    errorStr += f"DBE Switch Ingress Port 3 expected {gen3StreamStats[3].pkts} pkts but received {switchPyIf.core.ingPorts[3].portStats.getPortPkts()} pkts instead.\n"

  if(switchPyIf.core.ingPorts[3].portStats.getPortBytes() != gen3StreamStats[3].bytes):
    error = True
    errorStr += f"DBE Switch Ingress Port 3 expected {gen3StreamStats[3].bytes} bytes but received {switchPyIf.core.ingPorts[3].portStats.getPortBytes()} bytes instead.\n"

  #####################
  # Egress Port 0
  #####################
  if(switchPyIf.core.egrPorts[0].portStats.getPortPkts() != ana0StreamStats.pkts):
    error = True
    errorStr += f"DBE Switch Egress Port 0 expected {ana0StreamStats.pkts} pkts but received {switchPyIf.core.egrPorts[0].portStats.getPortPkts()} pkts instead.\n"

  if(switchPyIf.core.egrPorts[0].portStats.getPortBytes() != ana0StreamStats.bytes):
    error = True
    errorStr += f"DBE Switch Egress Port 0 expected {ana0StreamStats.bytes} bytes but received {switchPyIf.core.egrPorts[0].portStats.getPortBytes()} bytes instead.\n"

  egrPortError = await cocotb.external(switchPyIf.core.egrPorts[0].anyErrors)()
  if(egrPortError):
    error = True
    errorStr += f"DBE Switch Egress Port 0 had errors.\n"
    errorStr += await cocotb.external(switchPyIf.core.egrPorts[0].getErrorStatusInfo)()

  #####################
  # Egress Port 1
  #####################
  if(switchPyIf.core.egrPorts[1].portStats.getPortPkts() != ana1StreamStats.pkts):
    error = True
    errorStr += f"DBE Switch Egress Port 1 expected {ana1StreamStats.pkts} pkts but received {switchPyIf.core.egrPorts[1].portStats.getPortPkts()} pkts instead.\n"

  if(switchPyIf.core.egrPorts[1].portStats.getPortBytes() != ana1StreamStats.bytes):
    error = True
    errorStr += f"DBE Switch Egress Port 1 expected {ana1StreamStats.bytes} bytes but received {switchPyIf.core.egrPorts[1].portStats.getPortBytes()} bytes instead.\n"

  egrPortError = await cocotb.external(switchPyIf.core.egrPorts[1].anyErrors)()
  if(egrPortError):
    error = True
    errorStr += f"DBE Switch Egress Port 1 had errors.\n"
    errorStr += await cocotb.external(switchPyIf.core.egrPorts[1].getErrorStatusInfo)()

  #####################
  # Egress Port 2
  #####################
  if(switchPyIf.core.egrPorts[2].portStats.getPortPkts() != ana2StreamStats.pkts):
    error = True
    errorStr += f"DBE Switch Egress Port 2 expected {ana2StreamStats.pkts} pkts but received {switchPyIf.core.egrPorts[2].portStats.getPortPkts()} pkts instead.\n"

  if(switchPyIf.core.egrPorts[2].portStats.getPortBytes() != ana2StreamStats.bytes):
    error = True
    errorStr += f"DBE Switch Egress Port 2 expected {ana2StreamStats.bytes} bytes but received {switchPyIf.core.egrPorts[2].portStats.getPortBytes()} bytes instead.\n"
  
  egrPortError = await cocotb.external(switchPyIf.core.egrPorts[2].anyErrors)()
  if(egrPortError):
    error = True
    errorStr += f"DBE Switch Egress Port 2 had errors.\n"
    errorStr += await cocotb.external(switchPyIf.core.egrPorts[2].getErrorStatusInfo)()

  #####################
  # Egress Port 3
  #####################
  if(switchPyIf.core.egrPorts[3].portStats.getPortPkts() != ana3StreamStats.pkts):
    error = True
    errorStr += f"DBE Switch Egress Port 3 expected {ana3StreamStats.pkts} pkts but received {switchPyIf.core.egrPorts[3].portStats.getPortPkts()} pkts instead.\n"

  if(switchPyIf.core.egrPorts[3].portStats.getPortBytes() != ana3StreamStats.bytes):
    error = True
    errorStr += f"DBE Switch Egress Port 3 expected {ana3StreamStats.bytes} bytes but received {switchPyIf.core.egrPorts[3].portStats.getPortBytes()} bytes instead.\n"
  
  egrPortError = await cocotb.external(switchPyIf.core.egrPorts[3].anyErrors)()
  if(egrPortError):
    error = True
    errorStr += f"DBE Switch Egress Port 3 had errors.\n"
    errorStr += await cocotb.external(switchPyIf.core.egrPorts[3].getErrorStatusInfo)()

  #####################
  # Analyzer 0
  #####################
  if(dut.o_ana0_rx_pkts.value != ana0StreamStats.pkts):
    error = True
    errorStr += f"Analyzer 0 expected {ana0StreamStats.pkts} pkts but received {dut.o_ana0_rx_pkts.value} pkts instead.\n"

  if(dut.o_ana0_rx_bytes.value != ana0StreamStats.bytes):
    error = True
    errorStr += f"Analyzer 0 expected {ana0StreamStats.bytes} bytes but received {dut.o_ana0_rx_bytes.value} bytes instead.\n"

  # StreamStats have default min/max values; only check if expecting packets in the first place
  if(ana0StreamStats.pkts!=0):
    if(dut.o_ana0_rx_min.value != ana0StreamStats.pktSizeMin):
      error = True
      errorStr += f"Analyzer 0 expected minimum packet size of {ana0StreamStats.pktSizeMin} bytes but smallest packet was actually {dut.o_ana0_rx_min.value} bytes instead.\n"

    if(dut.o_ana0_rx_max.value != ana0StreamStats.pktSizeMax):
      error = True
      errorStr += f"Analyzer 0 expected maximum packet size of {ana0StreamStats.pktSizeMax} bytes but largest packet was actually {dut.o_ana0_rx_max.value} bytes instead.\n"

  if(dut.o_ana0_rx_lat_errs.value != 0):
    error = True
    errorStr += f"Analyzer 0 expected 0 latency errors but got {dut.o_ana0_rx_lat_errs.value} errors instead.\n"

  if(dut.o_ana0_rx_fcs_errs.value != 0):
    error = True
    errorStr += f"Analyzer 0 expected 0 FCS errors but got {dut.o_ana0_rx_fcs_errs.value} errors instead.\n"

  #####################
  # Analyzer 1
  #####################
  if(dut.o_ana1_rx_pkts.value != ana1StreamStats.pkts):
    error = True
    errorStr += f"Analyzer 1 expected {ana1StreamStats.pkts} pkts but received {dut.o_ana1_rx_pkts.value} pkts instead.\n"

  if(dut.o_ana1_rx_bytes.value != ana1StreamStats.bytes):
    error = True
    errorStr += f"Analyzer 1 expected {ana1StreamStats.bytes} bytes but received {dut.o_ana1_rx_bytes.value} bytes instead.\n"

  # StreamStats have default min/max values; only check if expecting packets in the first place
  if(ana1StreamStats.pkts!=0):
    if(dut.o_ana1_rx_min.value != ana1StreamStats.pktSizeMin):
      error = True
      errorStr += f"Analyzer 1 expected minimum packet size of {ana1StreamStats.pktSizeMin} bytes but smallest packet was actually {dut.o_ana1_rx_min.value} bytes instead.\n"

    if(dut.o_ana1_rx_max.value != ana1StreamStats.pktSizeMax):
      error = True
      errorStr += f"Analyzer 1 expected maximum packet size of {ana1StreamStats.pktSizeMax} bytes but largest packet was actually {dut.o_ana1_rx_max.value} bytes instead.\n"

  if(dut.o_ana1_rx_lat_errs.value != 0):
    error = True
    errorStr += f"Analyzer 1 expected 0 latency errors but got {dut.o_ana1_rx_lat_errs.value} errors instead.\n"

  if(dut.o_ana1_rx_fcs_errs.value != 0):
    error = True
    errorStr += f"Analyzer 1 expected 0 FCS errors but got {dut.o_ana1_rx_fcs_errs.value} errors instead.\n"

  #####################
  # Analyzer 2
  #####################
  if(dut.o_ana2_rx_pkts.value != ana2StreamStats.pkts):
    error = True
    errorStr += f"Analyzer 2 expected {ana2StreamStats.pkts} pkts but received {dut.o_ana2_rx_pkts.value} pkts instead.\n"

  if(dut.o_ana2_rx_bytes.value != ana2StreamStats.bytes):
    error = True
    errorStr += f"Analyzer 2 expected {ana2StreamStats.bytes} bytes but received {dut.o_ana2_rx_bytes.value} bytes instead.\n"

  # StreamStats have default min/max values; only check if expecting packets in the first place
  if(ana2StreamStats.pkts!=0):
    if(dut.o_ana2_rx_min.value != ana2StreamStats.pktSizeMin):
      error = True
      errorStr += f"Analyzer 2 expected minimum packet size of {ana2StreamStats.pktSizeMin} bytes but smallest packet was actually {dut.o_ana2_rx_min.value} bytes instead.\n"

    if(dut.o_ana2_rx_max.value != ana2StreamStats.pktSizeMax):
      error = True
      errorStr += f"Analyzer 2 expected maximum packet size of {ana2StreamStats.pktSizeMax} bytes but largest packet was actually {dut.o_ana2_rx_max.value} bytes instead.\n"

  if(dut.o_ana2_rx_lat_errs.value != 0):
    error = True
    errorStr += f"Analyzer 2 expected 0 latency errors but got {dut.o_ana2_rx_lat_errs.value} errors instead.\n"

  if(dut.o_ana2_rx_fcs_errs.value != 0):
    error = True
    errorStr += f"Analyzer 2 expected 0 FCS errors but got {dut.o_ana2_rx_fcs_errs.value} errors instead.\n"

  #####################
  # Analyzer 3
  #####################
  if(dut.o_ana3_rx_pkts.value != ana3StreamStats.pkts):
    error = True
    errorStr += f"Analyzer 3 expected {ana3StreamStats.pkts} pkts but received {dut.o_ana3_rx_pkts.value} pkts instead.\n"

  if(dut.o_ana3_rx_bytes.value != ana3StreamStats.bytes):
    error = True
    errorStr += f"Analyzer 3 expected {ana3StreamStats.bytes} bytes but received {dut.o_ana3_rx_bytes.value} bytes instead.\n"

  # StreamStats have default min/max values; only check if expecting packets in the first place
  if(ana3StreamStats.pkts!=0):
    if(dut.o_ana3_rx_min.value != ana3StreamStats.pktSizeMin):
      error = True
      errorStr += f"Analyzer 3 expected minimum packet size of {ana3StreamStats.pktSizeMin} bytes but smallest packet was actually {dut.o_ana3_rx_min.value} bytes instead.\n"

    if(dut.o_ana3_rx_max.value != ana3StreamStats.pktSizeMax):
      error = True
      errorStr += f"Analyzer 3 expected maximum packet size of {ana3StreamStats.pktSizeMax} bytes but largest packet was actually {dut.o_ana3_rx_max.value} bytes instead.\n"

  if(dut.o_ana3_rx_lat_errs.value != 0):
    error = True
    errorStr += f"Analyzer 3 expected 0 latency errors but got {dut.o_ana3_rx_lat_errs.value} errors instead.\n"

  if(dut.o_ana3_rx_fcs_errs.value != 0):
    error = True
    errorStr += f"Analyzer 3 expected 0 FCS errors but got {dut.o_ana3_rx_fcs_errs.value} errors instead.\n"

  assert (not error), errorStr

#############################################
# Test
#############################################
@cocotb.coroutine
async def switchTest(dut, genTxPkts:int, minTxRateGbps:float, maxTxRateGbps:float, genTxErrors:int, switchConfig:SwitchConfig, enableDebug:bool):
  # Setup root-level logging provided by cocotb
  dut._log.setLevel(logging.INFO)

  # Define the components necessary for this testbench
  # Setup the AXI bus
  switch_aximm = AxiLiteMaster(AxiLiteBus.from_prefix(entity=dut, prefix="switch_aximm"), dut.axi_clk, dut.switch_aximm_reset)
  switch_aximm.write_if.log.setLevel(logging.WARN)
  switch_aximm.read_if.log.setLevel(logging.WARN)

  # Create a session, fpga, and core (DUT) for this testbench
  # Use dutPyIf object to interact with the output packetizer
  # Create a session, fpga, and core (DBE Switch) for this testbench
  # Use switchPyIf object to interact with the switch
  dbeSwitchCore = Switch(switchAddrOffset=0, fpgaWrFunction=None, fpgaRdFunction=None, numIngPorts=4, numEgrPorts=4, numStreams=64)
  switchSession = CocotbAxiLiteSession(switch_aximm, dbeSwitchCore.coreAddrBits)
  dutPyIf = CocotbCoreInterface(switchSession, dbeSwitchCore)

  if(enableDebug):
    LoggedObjectManager.enableDebugging(LoggedObject.DEBUG_CALLS)
    LoggedObjectManager.enableDebugging(LoggedObject.DEBUG_RDS_WRS)
    LoggedObjectManager.enableDebugging(LoggedObject.DEBUG_MSGS)

  # Immediately init all the signals the cocotb portion of the test is responsible for 
  await initTbSignals(dut)

  # Wait for TB to finish initing first
  dut._log.info("Waiting for Testbench to init")
  await tbInitDone(dut)

  # Release aximm_resets
  await reset_dut(resetsig=dut.switch_aximm_reset,clksig=dut.axi_clk, duration_ns=500)

  # Each ingress port of the DBE switch has a packet generator attached to it.
  # Each generates a fixed number of packets.
  # The generators themselves are responsible for determining packet sizes sent and other packet characteristics.
  # Start by finding out how many packets the analyzers should expected based on the switch config.
  # Only fill in minimum number of stats with faux values to prevent exceptions
  # Remove errored packets from the model FIRST since the model does not track packet errors
  # Later, use the real TX stats from the TB to reanalyze RX expectations
  gen0StreamStats = {0:StreamStats(streamId=0, clockRateMHz=400.0)}
  gen0StreamStats[0].pkts                 = genTxPkts - genTxErrors
  #gen0StreamStats[0].firstPacketTimestamp = 0
  #gen0StreamStats[0].lastPacketTimestamp  = 1

  gen1StreamStats = {1:StreamStats(streamId=1, clockRateMHz=405.0)}
  gen1StreamStats[1].pkts                 = genTxPkts - genTxErrors
  #gen1StreamStats[1].firstPacketTimestamp = 0
  #gen1StreamStats[1].lastPacketTimestamp  = 1

  gen2StreamStats = {2:StreamStats(streamId=2, clockRateMHz=410.0)}
  gen2StreamStats[2].pkts                 = genTxPkts - genTxErrors
  #gen2StreamStats[2].firstPacketTimestamp = 0
  #gen2StreamStats[2].lastPacketTimestamp  = 1

  gen3StreamStats = {3:StreamStats(streamId=3, clockRateMHz=415.078125)}
  gen3StreamStats[3].pkts                 = genTxPkts - genTxErrors
  #gen3StreamStats[3].firstPacketTimestamp = 0
  #gen3StreamStats[3].lastPacketTimestamp  = 1

  (ana0StreamStats, ana1StreamStats, ana2StreamStats, ana3StreamStats) = getRxExpectations(dut,
                                                                                           gen0StreamStats, gen1StreamStats, gen2StreamStats, gen3StreamStats,
                                                                                           switch=dutPyIf.core, switchConfig=switchConfig)

  # Ideally, the analyzers would run for a set amount of time so they don't stop as soon as they get the right answer.
  # For now, notify the analyzers how many packets to expect
  await prepareTbTxConfig(dut, genTxPkts, minTxRateGbps, maxTxRateGbps, genTxErrors)
  await prepareTbRxConfig(dut, ana0StreamStats, ana1StreamStats, ana2StreamStats, ana3StreamStats)

  dut._log.info("Configuring DBE Switch")
  await cocotb.external(dutPyIf.core.configAll)(switchConfig)
  dut._log.info("Done configuring DBE Switch")
  await configDone(dut, True)

  # Wait for generators/analyzers to finish
  dut._log.info("Starting Generators and Analyzers.")
  await tbTestDone(dut) 
  dut._log.info("Generators and Analyzers Finished! Checking results.")

  # Update our expectations based on what was actually transmitted by the generators
  gen0StreamStats[0].bytes      = dut.o_gen0_tx_bytes.value - dut.o_gen0_tx_err_bytes.value
  gen0StreamStats[0].pktSizeMin = dut.o_gen0_tx_min.value
  gen0StreamStats[0].pktSizeMax = dut.o_gen0_tx_max.value

  gen1StreamStats[1].bytes      = dut.o_gen1_tx_bytes.value - dut.o_gen0_tx_err_bytes.value
  gen1StreamStats[1].pktSizeMin = dut.o_gen1_tx_min.value
  gen1StreamStats[1].pktSizeMax = dut.o_gen1_tx_max.value

  gen2StreamStats[2].bytes      = dut.o_gen2_tx_bytes.value - dut.o_gen0_tx_err_bytes.value
  gen2StreamStats[2].pktSizeMin = dut.o_gen2_tx_min.value
  gen2StreamStats[2].pktSizeMax = dut.o_gen2_tx_max.value

  gen3StreamStats[3].bytes      = dut.o_gen3_tx_bytes.value - dut.o_gen0_tx_err_bytes.value
  gen3StreamStats[3].pktSizeMin = dut.o_gen3_tx_min.value
  gen3StreamStats[3].pktSizeMax = dut.o_gen3_tx_max.value

  # Run the model again to update outputs based on switch config
  (ana0StreamStats, ana1StreamStats, ana2StreamStats, ana3StreamStats) = getRxExpectations(dut,
                                                                                           gen0StreamStats, gen1StreamStats, gen2StreamStats, gen3StreamStats,
                                                                                           switch=dutPyIf.core, switchConfig=switchConfig)

  # We now have accurate expectaions for egress ports
  # Repair ingress expectations after pre-filtering aborted packets (used to check ing eth_stats against expectations) 
  gen0StreamStats[0].pkts  = genTxPkts
  gen0StreamStats[0].bytes = dut.o_gen0_tx_bytes.value
  gen1StreamStats[1].pkts  = genTxPkts
  gen1StreamStats[1].bytes = dut.o_gen1_tx_bytes.value
  gen2StreamStats[2].pkts  = genTxPkts
  gen2StreamStats[2].bytes = dut.o_gen2_tx_bytes.value
  gen3StreamStats[3].pkts  = genTxPkts
  gen3StreamStats[3].bytes = dut.o_gen3_tx_bytes.value

  # Check the Switch Port Stats
  await cocotb.external(dutPyIf.core.updatePortStats)()
  portStatsStr = await cocotb.external(dutPyIf.core.getIngPortStatsInfo)()
  dut._log.info(portStatsStr)
  portStatsStr = await cocotb.external(dutPyIf.core.getEgrPortStatsInfo)()
  dut._log.info(portStatsStr)

  # Check results!
  await checkTestResults(dut, dutPyIf,
                         gen0StreamStats, gen1StreamStats, gen2StreamStats, gen3StreamStats, 
                         ana0StreamStats, ana1StreamStats, ana2StreamStats, ana3StreamStats)

  raise TestSuccess("Test passed.")

####################################################
# Config for the DBE Switch
####################################################
def getTestSwitchConfig(numIngPorts, numEgrPorts, n_to_1_port_mapping):
  switchConfig = SwitchConfig()

  # Find unique egress ports for destinations
  assert (n_to_1_port_mapping<=numIngPorts), f"Invalid test config! n_to_1_port_mapping={n_to_1_port_mapping} must be <= numIngPorts={numIngPorts}"
  numUniqueOutputOptions = math.ceil(numIngPorts/n_to_1_port_mapping)
  outputOptions = random.sample(range(numEgrPorts),numUniqueOutputOptions)


  # Create a list of choices reflecting n_to_1 parameter
  # A choice will be represented more than once in list if n_to_1_port_mapping>1
  outputChoices = [None] * numIngPorts
  choiceId = 0
  remainingChoices = numIngPorts
  while remainingChoices > 0:
    egrDest = random.choice(outputOptions)
    if(remainingChoices>=n_to_1_port_mapping):
      for choiceOffset in range(n_to_1_port_mapping):
        outputChoices[choiceId+choiceOffset] = egrDest
      remainingChoices -= n_to_1_port_mapping
    else:
      outputChoices[choiceId] = egrDest
      remainingChoices -= 1
    # Delete the choice for next round
    outputOptions.pop(outputOptions.index(outputChoices[choiceId]))
    choiceId += n_to_1_port_mapping


  # Finally decide which ingress port is mapped where
  egrDestMap = random.sample(outputChoices,numIngPorts)

  for ipId in range(numIngPorts):
    switchConfig.addIngressPortConfig(SwitchIngressPortConfig())
    # Populate the Ingress Port config
    switchConfig.ingPortConfigs[ipId].ingPortId = ipId
    switchConfig.ingPortConfigs[ipId].luMode = 0 # 0 = Port-based lookups

    # Populate an entry for the corresponding Ingress Port (only 1 entry needed)
    switchConfig.ingPortConfigs[ipId].addLookupEntry(SwitchLookupEntry())
    # Mirror generator config for now
    switchConfig.ingPortConfigs[ipId].luEntries[0].valid     = 1
    switchConfig.ingPortConfigs[ipId].luEntries[0].entryId   = ipId
    switchConfig.ingPortConfigs[ipId].luEntries[0].egrPortId = egrDestMap[ipId]
    switchConfig.ingPortConfigs[ipId].luEntries[0].broadcast = 0
    switchConfig.ingPortConfigs[ipId].luEntries[0].snoop     = 0
    print(f"Mapping Switch Ingress Port {ipId} to Egress Port {egrDestMap[ipId]}")

  return switchConfig


####################################################
# Create different test cases
####################################################
numIngPorts = 4
numEgrPorts = 4
for n_to_1 in range(1,numIngPorts+1):
  n_to_1_port_mapping = n_to_1
  switchConfig = getTestSwitchConfig(numIngPorts, numEgrPorts, n_to_1_port_mapping)

  genTxPkts   = 100
  # Make sure the egress ports are undersubscribed in aggregate
  maxTxRateGbps = 400/n_to_1_port_mapping-1 # -1 to have a small buffer
  minTxRateGbps = maxTxRateGbps-50
  genTxErrors = 0 #100

  parameterize_test(switchTest,
                    f"SwitchTest_Undersubscribed_{n_to_1_port_mapping}_to_1",
                    copy.copy(genTxPkts),
                    copy.copy(minTxRateGbps),
                    copy.copy(maxTxRateGbps),
                    copy.copy(genTxErrors),
                    copy.deepcopy(switchConfig),
                    False)

set_top_level(top_level="dbe_switch_cocotb_1_0", top_level_type="entity", top_level_library="siriushdl")


