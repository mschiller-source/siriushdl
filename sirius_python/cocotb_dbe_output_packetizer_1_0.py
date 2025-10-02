##################################################################################
#
##################################################################################
# Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
# Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
##################################################################################
import cocotb, logging
from vcst.utils import set_top_level,parameterize_test
from cocotb.result import TestSuccess, TestFailure
from cocotb.triggers import Edge, Timer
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
  dut.i_start_ext_client.value  = 0
  dut.i_aximm_config_done.value = 0
  dut.i_data_gen_bytes.value    = 0
  dut.i_ana0_rx_pkts.value      = 0
  dut.i_ana1_rx_pkts.value      = 0
  dut.i_ana2_rx_pkts.value      = 0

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

# Function to start the external client after the generator/switch have been configured
async def tbStartExtClient(dut):
  dut.i_start_ext_client.value = 1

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
# This testbench generates 1008 bytes of data per xfer from 2 clients simulatenously.
# Starting at stream ID 0 and 32, 1008 bytes are "generated" by faux subband generators until AT LEAST dataGenBytes are created by each client.
# The DBE switch is configured to forward streams to some number of egress ports either explicitly or implicitly (broadcast/snoop).
# This function determines how many packets the generator produces.
def getTxExpectations(dut,
                      queueUpdateRateCycles:int, queueUpdateBytes:int, totalQueueBytesToSend:int,
                      outputPacketizer:OutputPacketizer, outputPacketizerConfig:OutputPacketizerConfig)->dict[StreamStats]:

  numStreams = outputPacketizer.numStreams

  # Model clients that provide queue updates to an output packetizer
  genClientModel1 = GenClientModel(0, numStreams//2, queueUpdateRateCycles, queueUpdateBytes, totalQueueBytesToSend)
  genClientModel2 = GenClientModel(numStreams//2, numStreams//2, queueUpdateRateCycles, queueUpdateBytes, totalQueueBytesToSend)
  outputPacketizerModel1 = OutputPacketizerModel(outputPacketizerConfig, clockRateMHz=390.625)

  # Run the packetizer model with both clients
  genStreamStats = outputPacketizerModel1.run(dut, genClientModel1, genClientModel2)
  portStats = aggregateStreamStats(genStreamStats, clockRateMHz=390.625)
  dut._log.info("Packetizer Tx Stats")
  dut._log.info(str(portStats))
  
  return genStreamStats

# Each ingress port of the DBE switch has a packet generator attached to it.
# This testbench generates 1008 bytes of data per xfer from 2 clients simulatenously.
# Starting at stream ID 0 and 32, 1008 bytes are "generated" by faux subband generators until AT LEAST dataGenBytes are created by each client.
# The DBE switch is configured to forward streams to some number of egress ports either explicitly or implicitly (broadcast/snoop)
# This function determines how the packets generated by the output packetizer are forwarded to egress ports.
def getRxExpectations(dut,
                      genStreamStats:dict[StreamStats],
                      switch:Switch, switchConfig:SwitchConfig)->tuple[StreamStats,...]:

  # The packetizer is connected to ingPortId = 0 for this test
  switchModel = DbeSwitchModel(switchConfig, switch.numPorts, switch.ingAllowed, switch.egrAllowed, switch.hairpinAllowed)
  # Use the StreamStats dictionary from the generator to run against Ingress Port 0's Classifier
  interimStreamStats = switchModel.runIngressPort(0, genStreamStats)
  # Use the StreamStats dictionary from Egress Port 0 to run against Ingress Port 1's Classifier
  # because the TB loops back everything from Egress Port 0 (Analyzer 0) to Ingress Port 1
  interimStreamStats = switchModel.runIngressPort(1, switchModel.egrStreamStats[0])
  ana0StreamStats = switchModel.getEgrPortStats(0, egrClockRateMHz=415.078125)
  ana1StreamStats = switchModel.getEgrPortStats(1, egrClockRateMHz=400.0)
  ana2StreamStats = switchModel.getEgrPortStats(2, egrClockRateMHz=405.0)
  return (ana0StreamStats, ana1StreamStats, ana2StreamStats)

# Notify the analyzers how many packets to expect for now.
# Ideally, the analyzers should run for a set amount of time so they don't stop as soon as they get the right answer.
async def prepareTbTxExpectations(dut, dataGenBytes:int):
  # Drive the expectations
  dut.i_data_gen_bytes.value = dataGenBytes

# Notify the analyzers how many packets to expect for now.
# Ideally, the analyzers should run for a set amount of time so they don't stop as soon as they get the right answer.
async def prepareTbRxExpectations(dut, ana0StreamStats:StreamStats, ana1StreamStats:StreamStats, ana2StreamStats:StreamStats):
  # Drive the expectations
  dut.i_ana0_rx_pkts.value = ana0StreamStats.pkts
  dut.i_ana1_rx_pkts.value = ana1StreamStats.pkts
  dut.i_ana2_rx_pkts.value = ana2StreamStats.pkts

#############################################
# Validation
#############################################
# Verify the analyzers stats match expectations
async def checkTestResults(dut,
                           gen0StreamStats:dict[StreamStats], switchCore:Switch,
                           ana0StreamStats:StreamStats, ana1StreamStats:StreamStats, ana2StreamStats:StreamStats):
  error = False
  errorStr = "TB Errors:\n"

  # Aggregate results from the generator to compare against the DBE Switch stats
  ingPort0ExpectedStats = StreamStats(streamId=-1, clockRateMHz=390.625)
  for streamId in gen0StreamStats:
    ingPort0ExpectedStats.pkts  += gen0StreamStats[streamId].pkts
    ingPort0ExpectedStats.bytes += gen0StreamStats[streamId].bytes

  #####################
  # Ingress Port 0
  #####################
  if(switchCore.ingPorts[0].portStats.getPortPkts() != ingPort0ExpectedStats.pkts):
    error = True
    errorStr += f"DBE Switch Ingress Port 0 expected {ingPort0ExpectedStats.pkts} pkts but received {switchCore.ingPorts[0].portStats.getPortPkts()} pkts instead.\n"

  if(switchCore.ingPorts[0].portStats.getPortBytes() != ingPort0ExpectedStats.bytes):
    error = True
    errorStr += f"DBE Switch Ingress Port 0 expected {ingPort0ExpectedStats.bytes} bytes but received {switchCore.ingPorts[0].portStats.getPortBytes()} bytes instead.\n"

  #####################
  # Ingress Port 1
  #####################
  # Ingress Port 1 is looped back from Egress Port 0 (Analyzer 0) so Ingress Port 1 stats should match Analyzer 0 expected stats
  if(switchCore.ingPorts[1].portStats.getPortPkts() != ana0StreamStats.pkts):
    error = True
    errorStr += f"DBE Switch Ingress Port 1 expected {ana0StreamStats.pkts} pkts but received {switchCore.ingPorts[1].portStats.getPortPkts()} pkts instead.\n"

  if(switchCore.ingPorts[1].portStats.getPortBytes() != ana0StreamStats.bytes):
    error = True
    errorStr += f"DBE Switch Ingress Port 1 expected {ana0StreamStats.bytes} bytes but received {switchCore.ingPorts[1].portStats.getPortBytes()} bytes instead.\n"

  #####################
  # Egress Port 0
  #####################
  if(switchCore.egrPorts[0].portStats.getPortPkts() != ana0StreamStats.pkts):
    error = True
    errorStr += f"DBE Switch Egress Port 0 expected {ana0StreamStats.pkts} pkts but received {switchCore.egrPorts[0].portStats.getPortPkts()} pkts instead.\n"

  if(switchCore.egrPorts[0].portStats.getPortBytes() != ana0StreamStats.bytes):
    error = True
    errorStr += f"DBE Switch Egress Port 0 expected {ana0StreamStats.bytes} bytes but received {switchCore.egrPorts[0].portStats.getPortBytes()} bytes instead.\n"

  egrPortError = await cocotb.external(switchCore.egrPorts[0].anyErrors)()
  if(egrPortError):
    error = True
    errorStr += f"DBE Switch Egress Port 0 had errors.\n"
    errorStr += await cocotb.external(switchCore.egrPorts[0].getErrorStatusInfo)()

  #####################
  # Egress Port 1
  #####################
  if(switchCore.egrPorts[1].portStats.getPortPkts() != ana1StreamStats.pkts):
    error = True
    errorStr += f"DBE Switch Egress Port 1 expected {ana1StreamStats.pkts} pkts but received {switchCore.egrPorts[1].portStats.getPortPkts()} pkts instead.\n"

  if(switchCore.egrPorts[1].portStats.getPortBytes() != ana1StreamStats.bytes):
    error = True
    errorStr += f"DBE Switch Egress Port 1 expected {ana1StreamStats.bytes} bytes but received {switchCore.egrPorts[1].portStats.getPortBytes()} bytes instead.\n"

  egrPortError = await cocotb.external(switchCore.egrPorts[1].anyErrors)()
  if(egrPortError):
    error = True
    errorStr += f"DBE Switch Egress Port 1 had errors.\n"
    errorStr += await cocotb.external(switchCore.egrPorts[1].getErrorStatusInfo)()

  #####################
  # Egress Port 2
  #####################
  if(switchCore.egrPorts[2].portStats.getPortPkts() != ana2StreamStats.pkts):
    error = True
    errorStr += f"DBE Switch Egress Port 2 expected {ana2StreamStats.pkts} pkts but received {switchCore.egrPorts[2].portStats.getPortPkts()} pkts instead.\n"

  if(switchCore.egrPorts[2].portStats.getPortBytes() != ana2StreamStats.bytes):
    error = True
    errorStr += f"DBE Switch Egress Port 2 expected {ana2StreamStats.bytes} bytes but received {switchCore.egrPorts[2].portStats.getPortBytes()} bytes instead.\n"
  
  egrPortError = await cocotb.external(switchCore.egrPorts[2].anyErrors)()
  if(egrPortError):
    error = True
    errorStr += f"DBE Switch Egress Port 2 had errors.\n"
    errorStr += await cocotb.external(switchCore.egrPorts[2].getErrorStatusInfo)()

  #####################
  # Analyzer 0
  #####################
  if(dut.o_ana0_rx_pkts.value != ana0StreamStats.pkts):
    error = True
    errorStr += f"Analyzer 0 expected {ana0StreamStats.pkts} pkts but received {dut.o_ana0_rx_pkts.value} pkts instead.\n"

  if(dut.o_ana0_rx_bytes.value != ana0StreamStats.bytes):
    error = True
    errorStr += f"Analyzer 0 expected {ana0StreamStats.bytes} bytes but received {dut.o_ana0_rx_bytes.value} bytes instead.\n"

  if(dut.o_ana0_rx_min.value != ana0StreamStats.pktSizeMin):
    error = True
    errorStr += f"Analyzer 0 expected minimum packet size of {ana0StreamStats.pktSizeMin} bytes but smallest packet was actually {dut.o_ana0_rx_min.value} bytes instead.\n"

  if(dut.o_ana0_rx_max.value != ana0StreamStats.pktSizeMax):
    error = True
    errorStr += f"Analyzer 0 expected maximum packet size of {ana0StreamStats.pktSizeMax} bytes but largest packet was actually {dut.o_ana0_rx_max.value} bytes instead.\n"

  #####################
  # Analyzer 1
  #####################
  if(dut.o_ana1_rx_pkts.value != ana1StreamStats.pkts):
    error = True
    errorStr += f"Analyzer 1 expected {ana1StreamStats.pkts} pkts but received {dut.o_ana1_rx_pkts.value} pkts instead.\n"

  if(dut.o_ana1_rx_bytes.value != ana1StreamStats.bytes):
    error = True
    errorStr += f"Analyzer 1 expected {ana1StreamStats.bytes} bytes but received {dut.o_ana1_rx_bytes.value} bytes instead.\n"

  if(dut.o_ana1_rx_min.value != ana1StreamStats.pktSizeMin):
    error = True
    errorStr += f"Analyzer 1 expected minimum packet size of {ana1StreamStats.pktSizeMin} bytes but smallest packet was actually {dut.o_ana1_rx_min.value} bytes instead.\n"

  if(dut.o_ana1_rx_max.value != ana1StreamStats.pktSizeMax):
    error = True
    errorStr += f"Analyzer 1 expected maximum packet size of {ana1StreamStats.pktSizeMax} bytes but largest packet was actually {dut.o_ana1_rx_max.value} bytes instead.\n"

  #####################
  # Analyzer 2
  #####################
  if(dut.o_ana2_rx_pkts.value != ana2StreamStats.pkts):
    error = True
    errorStr += f"Analyzer 2 expected {ana2StreamStats.pkts} pkts but received {dut.o_ana2_rx_pkts.value} pkts instead.\n"

  if(dut.o_ana2_rx_bytes.value != ana2StreamStats.bytes):
    error = True
    errorStr += f"Analyzer 2 expected {ana2StreamStats.bytes} bytes but received {dut.o_ana2_rx_bytes.value} bytes instead.\n"

  if(dut.o_ana2_rx_min.value != ana2StreamStats.pktSizeMin):
    error = True
    errorStr += f"Analyzer 2 expected minimum packet size of {ana2StreamStats.pktSizeMin} bytes but smallest packet was actually {dut.o_ana2_rx_min.value} bytes instead.\n"

  if(dut.o_ana2_rx_max.value != ana2StreamStats.pktSizeMax):
    error = True
    errorStr += f"Analyzer 2 expected maximum packet size of {ana2StreamStats.pktSizeMax} bytes but largest packet was actually {dut.o_ana2_rx_max.value} bytes instead.\n"

  #####################
  # Parser 0
  #####################
  if(dut.o_parser0_etype_err_cnt.value != 0):
    error = True
    errorStr += f"Parser 0 expected an IPv4 ethertype but received {dut.o_parser0_etype_err_cnt.value} packets with an unexpected ethertype.\n"

  if(dut.o_parser0_ipv4_hdr_err_cnt.value != 0):
    error = True
    errorStr += f"Parser 0 received {dut.o_parser0_ipv4_hdr_err_cnt.value} packets with an invalid IPv4 header checksum.\n"

  if(dut.o_parser0_ipv4_prot_err_cnt.value != 0):
    error = True
    errorStr += f"Parser 0 expected IPv4 packets with an inner protocol of UDP but received {dut.o_parser0_ipv4_prot_err_cnt.value} packets with an unexpected IPv4 inner protocol.\n"

  #####################
  # Parser 1
  #####################
  if(dut.o_parser1_etype_err_cnt.value != 0):
    error = True
    errorStr += f"Parser 1 expected an IPv4 ethertype but received {dut.o_parser1_etype_err_cnt.value} packets with an unexpected ethertype.\n"

  if(dut.o_parser1_ipv4_hdr_err_cnt.value != 0):
    error = True
    errorStr += f"Parser 1 received {dut.o_parser1_ipv4_hdr_err_cnt.value} packets with an invalid IPv4 header checksum.\n"

  if(dut.o_parser1_ipv4_prot_err_cnt.value != 0):
    error = True
    errorStr += f"Parser 1 expected IPv4 packets with an inner protocol of UDP but received {dut.o_parser1_ipv4_prot_err_cnt.value} packets with an unexpected IPv4 inner protocol.\n"

  #####################
  # Parser 2
  #####################
  if(dut.o_parser2_etype_err_cnt.value != 0):
    error = True
    errorStr += f"Parser 2 expected an IPv4 ethertype but received {dut.o_parser2_etype_err_cnt.value} packets with an unexpected ethertype.\n"

  if(dut.o_parser2_ipv4_hdr_err_cnt.value != 0):
    error = True
    errorStr += f"Parser 2 received {dut.o_parser2_ipv4_hdr_err_cnt.value} packets with an invalid IPv4 header checksum.\n"

  if(dut.o_parser2_ipv4_prot_err_cnt.value != 0):
    error = True
    errorStr += f"Parser 2 expected IPv4 packets with an inner protocol of UDP but received {dut.o_parser2_ipv4_prot_err_cnt.value} packets with an unexpected IPv4 inner protocol.\n"

  if(error):
    assert False, errorStr

#############################################
# Test
#############################################
@cocotb.coroutine
async def packetGenTest(dut, dataGenBytes:int, packetizerConfig:OutputPacketizerConfig, switchConfig:SwitchConfig, enableDebug:bool):
  # Setup root-level logging provided by cocotb
  dut._log.setLevel(logging.INFO)

  # Define the components necessary for this testbench
  # Setup the AXI buses
  gen_aximm = AxiLiteMaster(AxiLiteBus.from_prefix(entity=dut, prefix="gen_aximm"), dut.axi_clk, dut.gen_aximm_reset)
  gen_aximm.write_if.log.setLevel(logging.WARN)
  gen_aximm.read_if.log.setLevel(logging.WARN)

  switch_aximm = AxiLiteMaster(AxiLiteBus.from_prefix(entity=dut, prefix="switch_aximm"), dut.axi_clk, dut.switch_aximm_reset)
  switch_aximm.write_if.log.setLevel(logging.WARN)
  switch_aximm.read_if.log.setLevel(logging.WARN)

  # Release aximm_resets
  await reset_dut(resetsig=dut.gen_aximm_reset,clksig=dut.axi_clk, duration_ns=500)
  await reset_dut(resetsig=dut.switch_aximm_reset,clksig=dut.axi_clk, duration_ns=500)

  # Create a session, fpga, and core (DUT) for this testbench
  # Use dutPyIf object to interact with the output packetizer
  dutAddrBits = math.ceil(math.log(gen_mm.DBE_OUTPUT_PACKETIZER_SIZE,2))
  dutRegWdith = 32
  genSession = CocotbAxiLiteSession(gen_aximm, dutAddrBits)
  dutPyIf = CocotbCoreInterface(genSession, dutAddrBits, dutRegWdith)
  dutCore = OutputPacketizer(outputPacketizerAddrOffset=0, fpgaWrFunction=dutPyIf.write, fpgaRdFunction=dutPyIf.read, generatorId=0)

  # Create a session, fpga, and core (DBE Switch) for this testbench
  # Use switchPyIf object to interact with the switch
  switchAddrBits = math.ceil(math.log(switch_mm.DBE_SWITCH_SIZE,2))
  switchRegWdith = 32
  switchSession = CocotbAxiLiteSession(switch_aximm, switchAddrBits)
  switchPyIf = CocotbCoreInterface(switchSession, switchAddrBits, switchRegWdith)
  dbeSwitchCore = await cocotb.external(Switch)(switchAddrOffset=0, fpgaWrFunction=switchPyIf.write, fpgaRdFunction=switchPyIf.read)

  if(enableDebug):
    LoggedObjectManager.enableDebugging(LoggedObject.DEBUG_CALLS)
    LoggedObjectManager.enableDebugging(LoggedObject.DEBUG_RDS_WRS)
    LoggedObjectManager.enableDebugging(LoggedObject.DEBUG_MSGS)

  # Immediately init all the signals the cocotb portion of the test is responsible for 
  await initTbSignals(dut)

  # Wait for TB to finish initing first
  dut._log.info("Waiting for Testbench to init")
  await tbInitDone(dut)

  # Each ingress port of the DBE switch has a packet generator attached to it.
  # This testbench generates 1008 bytes of data per chunk from 2 clients simulatenously.
  # Starting at stream ID 0 and 32, 1008 bytes are "generated" by faux subband generators until AT LEAST dataGenBytes are created by each client.
  # The DBE switch is configured to forward streams to some number of egress ports either explicitly or implicitly (broadcast/snoop)
  gen0StreamStats = getTxExpectations(dut,
                                      queueUpdateRateCycles=17, queueUpdateBytes=1008, totalQueueBytesToSend=dataGenBytes,
                                      outputPacketizer=dutCore, outputPacketizerConfig=packetizerConfig)

  (ana0StreamStats, ana1StreamStats, ana2StreamStats) = getRxExpectations(dut,
                                                                          gen0StreamStats,
                                                                          switch=dbeSwitchCore, switchConfig=switchConfig)

  # Notify the analyzers how many packets to expect for now.
  # Ideally, the analyzers should run for a set amount of time so they don't stop as soon as they get the right answer.
  await prepareTbTxExpectations(dut, dataGenBytes)
  await prepareTbRxExpectations(dut, ana0StreamStats, ana1StreamStats, ana2StreamStats)

  dut._log.info("Configuring Output Packetizer")
  await configDone(dut, False)
  await cocotb.external(dutCore.configAll)(packetizerConfig)
  dut._log.info("Done configuring Output Packetizer")
  dut._log.info("Configuring DBE Switch")
  await cocotb.external(dbeSwitchCore.configAll)(switchConfig)
  dut._log.info("Done configuring DBE Switch")
  await configDone(dut, True)

  dut._log.info("Starting Generator and Analyzer")
  await cocotb.external(dutCore.enableAll)()

  # Start the external client (might not be used depending on the output_packetizer configuration)
  await tbStartExtClient(dut) 

  #await Timer(100, units='us')

  #await cocotb.external(dutCore.disableAll)()
  #await Timer(1, units='us')
  #await cocotb.external(dutCore.enableAll)()

  # Wait for generators/analyzers to finish
  await tbTestDone(dut) 

  dut._log.info("Generators and Analyzers Finished! Checking results.")

  # Check the Switch Port Stats
  await cocotb.external(dbeSwitchCore.updatePortStats)()
  portStatsStr = await cocotb.external(dbeSwitchCore.getIngPortStatsInfo)()
  dut._log.info(portStatsStr)
  portStatsStr = await cocotb.external(dbeSwitchCore.getEgrPortStatsInfo)()
  dut._log.info(portStatsStr)

  # Check results!
  await checkTestResults(dut, gen0StreamStats, dbeSwitchCore, ana0StreamStats, ana1StreamStats, ana2StreamStats)

  raise TestSuccess("Test passed.")

####################################################
# Config for the Output Packetizer
####################################################
numExternalEthMacs= 2
numStreamsInTest = 64

packetizerConfig = OutputPacketizerConfig()

# Initialize the config structure
for egressPort in range(numExternalEthMacs):
  packetizerConfig.addEgressPortConfig(OutputPacketizerEgressPortConfig())

  # Populate egress port config
  packetizerConfig.egressPortConfigs[egressPort].portId           = egressPort
  packetizerConfig.egressPortConfigs[egressPort].macDa            = int(f"0x7E012345678{egressPort}",16)
  packetizerConfig.egressPortConfigs[egressPort].macSa            = int(f"0x7E9ABCDEF10{egressPort}",16)
  packetizerConfig.egressPortConfigs[egressPort].numVlans         = egressPort
  packetizerConfig.egressPortConfigs[egressPort].vlan1.tpid       = 0x8100
  packetizerConfig.egressPortConfigs[egressPort].vlan1.pbit       = 7
  packetizerConfig.egressPortConfigs[egressPort].vlan1.dei        = 0
  packetizerConfig.egressPortConfigs[egressPort].vlan1.vid        = int(f"0x10{egressPort}",16)
  packetizerConfig.egressPortConfigs[egressPort].vlan2.tpid       = 0x0
  packetizerConfig.egressPortConfigs[egressPort].vlan2.pbit       = 0
  packetizerConfig.egressPortConfigs[egressPort].vlan2.dei        = 0
  packetizerConfig.egressPortConfigs[egressPort].vlan2.vid        = 0x0
  packetizerConfig.egressPortConfigs[egressPort].etype            = 0x0800 # IPv4
  packetizerConfig.egressPortConfigs[egressPort].dscp             = 0
  packetizerConfig.egressPortConfigs[egressPort].ipv4Sa.ipAddrStr = f"192.168.1.{egressPort}"
  packetizerConfig.egressPortConfigs[egressPort].udpDp            = 0
  packetizerConfig.egressPortConfigs[egressPort].udpSp            = 0
  packetizerConfig.egressPortConfigs[egressPort].txRate           = 0

# Initialize the config structure
for stream in range(numStreamsInTest):
  packetizerConfig.addStreamConfig(OutputPacketizerStreamConfig())
  # Populate stream config
  packetizerConfig.streamConfigs[stream].streamValid          = 1
  packetizerConfig.streamConfigs[stream].streamId             = stream
  packetizerConfig.streamConfigs[stream].ipv4Da.ipAddrStr     = f"192.168.2.{stream}"
  packetizerConfig.streamConfigs[stream].udpDp                = 0
  packetizerConfig.streamConfigs[stream].udpSp                = 0
  # Total number of streams shared between clients so keep first half of streams aligned with size used by second half of streams
  packetizerConfig.streamConfigs[stream].pktSize              = 2000 + 10 * stream
  packetizerConfig.streamConfigs[stream].txRate               = 0
  packetizerConfig.streamConfigs[stream].egrPortId            = stream % numExternalEthMacs
  packetizerConfig.streamConfigs[stream].broadcast            = 0
  packetizerConfig.streamConfigs[stream].snoop                = 0

dataGenBytes = int(1E6)
# Initialize the client config
packetizerConfig.addInternalClientConfig(OutputPacketizerInternalClientConfig(clientId=0))
packetizerConfig.internalClientConfigs[0].genMode = 2
packetizerConfig.internalClientConfigs[0].genNumStreams = 32
packetizerConfig.internalClientConfigs[0].genStartStreamId = 0
packetizerConfig.internalClientConfigs[0].genLimit = dataGenBytes
packetizerConfig.internalClientConfigs[0].queueUpdateCycles = 17
packetizerConfig.internalClientConfigs[0].queueUpdateBytes = 1008

packetizerConfig.addInternalClientConfig(OutputPacketizerInternalClientConfig(clientId=0))
packetizerConfig.internalClientConfigs[1].genMode = 2
packetizerConfig.internalClientConfigs[1].genNumStreams = 32
packetizerConfig.internalClientConfigs[1].genStartStreamId = 32
packetizerConfig.internalClientConfigs[1].genLimit = dataGenBytes
packetizerConfig.internalClientConfigs[1].queueUpdateCycles = 17
packetizerConfig.internalClientConfigs[1].queueUpdateBytes = 1008

packetizerConfig.addSchedConfig(OutputPacketizerConfig())
packetizerConfig.schedConfig.schedGenMode = 0 # 0 --> Infinite; 1 --> Packet-based Limits
packetizerConfig.schedConfig.schedGenLimit = 1 # Number of packets to generate

####################################################
# Config for the DBE Switch
####################################################
numIngPorts = 2
numEgrPorts = 3
numEntries  = 64
switchConfig = SwitchConfig()

#############################
# Ing Port 0 (Generator)
#############################
ingPort = 0
switchConfig.addIngressPortConfig(SwitchIngressPortConfig())
# Populate the Ingress Port config
switchConfig.ingPortConfigs[ingPort].ingPortId = ingPort
switchConfig.ingPortConfigs[ingPort].luMode = 1 # 1 = StreamID-based lookups

# Populate an entry for each stream configured 
for index in range(len(packetizerConfig.streamConfigs)):
  switchConfig.ingPortConfigs[ingPort].addLookupEntry(SwitchLookupEntry())
  # Mirror generator config for now
  switchConfig.ingPortConfigs[ingPort].luEntries[index].valid     = packetizerConfig.streamConfigs[index].streamValid
  switchConfig.ingPortConfigs[ingPort].luEntries[index].entryId   = packetizerConfig.streamConfigs[index].streamId
  switchConfig.ingPortConfigs[ingPort].luEntries[index].egrPortId = packetizerConfig.streamConfigs[index].egrPortId
  switchConfig.ingPortConfigs[ingPort].luEntries[index].broadcast = packetizerConfig.streamConfigs[index].broadcast
  switchConfig.ingPortConfigs[ingPort].luEntries[index].snoop     = packetizerConfig.streamConfigs[index].snoop

#############################
# Ing Port 1 (Analyzer 0 Loopback)
#############################
ingPort = 1
switchConfig.addIngressPortConfig(SwitchIngressPortConfig())
# Populate the Ingress Port config
switchConfig.ingPortConfigs[ingPort].ingPortId = ingPort
switchConfig.ingPortConfigs[ingPort].luMode = 0 # 0 = Ingress Port-based lookups

# Populate an entry for the corresponding Ingress Port (only 1 entry needed)
switchConfig.ingPortConfigs[ingPort].addLookupEntry(SwitchLookupEntry())
# Mirror generator config for now
switchConfig.ingPortConfigs[ingPort].luEntries[0].valid     = 1
switchConfig.ingPortConfigs[ingPort].luEntries[0].entryId   = ingPort
switchConfig.ingPortConfigs[ingPort].luEntries[0].egrPortId = 2
switchConfig.ingPortConfigs[ingPort].luEntries[0].broadcast = 0
switchConfig.ingPortConfigs[ingPort].luEntries[0].snoop     = 0


parameterize_test(packetGenTest,"PacketGeneratorTest_Basic", dataGenBytes, packetizerConfig, switchConfig, False)

set_top_level(top_level="dbe_output_packetizer_cocotb_1_0", top_level_type="entity", top_level_library="siriushdl")


