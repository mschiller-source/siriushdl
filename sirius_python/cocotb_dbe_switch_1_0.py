##################################################################################
#
##################################################################################
# Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
# Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
##################################################################################
import cocotb, logging, random
from vcst.utils import set_top_level
from sirius_python.sirius_hdl_coco_helpers_1_0 import parameterize_test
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
# Config
#############################################

def getTestSwitchConfig(dut, numPorts:int)->SwitchConfig:
  switchConfig = SwitchConfig()

  for ipId in range(numPorts):
    # str() of a value is its bits from left to right, which is how cocotb 1.x indexed values
    if(str(dut.g_allow_ing.value)[ipId]=="1"):
      switchConfig.addIngressPortConfig(SwitchIngressPortConfig())
      # Populate the Ingress Port config
      switchConfig.ingPortConfigs[ipId].ingPortId = ipId
      switchConfig.ingPortConfigs[ipId].luMode = 0 # 0 = Port-based lookups

      # Populate an entry for the corresponding Ingress Port (only 1 entry needed)
      switchConfig.ingPortConfigs[ipId].addLookupEntry(SwitchLookupEntry())
      switchConfig.ingPortConfigs[ipId].luEntries[0].valid     = 1
      switchConfig.ingPortConfigs[ipId].luEntries[0].entryId   = ipId

      # Grab the egress port from the SLV (has downto range)
      egrPortBits = str(dut.g_port_mapping.value)[ipId*2:(ipId+1)*2]
      switchConfig.ingPortConfigs[ipId].luEntries[0].egrPortId = int(f"{egrPortBits[1]}{egrPortBits[0]}",2)

      switchConfig.ingPortConfigs[ipId].luEntries[0].broadcast = 0
      switchConfig.ingPortConfigs[ipId].luEntries[0].snoop     = 0

  return switchConfig

def getGeneratorTxConfig(dut, switchConfig:SwitchConfig)->list[TbGenTxConfig]:
  genTxPktsMin = 2000
  genTxPktsMax = genTxPktsMin + 200

  genTxErrorsMin = 200
  genTxErrorsMax = genTxErrorsMin + 20

  numPorts = 4
  genTxConfigs = [None] * numPorts

  # Create throughput pools for the valid egress destinations
  rxSrcs = [0] * numPorts
  rxThroughputs = [0.0] * numPorts
  for ipId in range(numPorts):
    # Count up how many ports are TX'd to the egress port
    rxSrcs[switchConfig.ingPortConfigs[ipId].luEntries[0].egrPortId] += 1
    rxThroughputs[switchConfig.ingPortConfigs[ipId].luEntries[0].egrPortId] = 400.0 - 1.0 # Give a small margin to keep it undersubscribed


  for ipId in range(numPorts):
    # Produce a range of throughput options
    maxTxRateGbps = rxThroughputs[switchConfig.ingPortConfigs[ipId].luEntries[0].egrPortId]/rxSrcs[switchConfig.ingPortConfigs[ipId].luEntries[0].egrPortId]
    minTxRateGbps = maxTxRateGbps-75

    genTxConfigs[ipId] = TbGenTxConfig(ipId)
    genTxConfigs[ipId].txPkts     = random.randint(genTxPktsMin, genTxPktsMax)
    genTxConfigs[ipId].txErrors   = random.randint(genTxErrorsMin, genTxErrorsMax)
    genTxConfigs[ipId].txRateGbps = random.uniform(minTxRateGbps, maxTxRateGbps)
    genTxConfigs[ipId].seed1      = random.randint(1,2**31-1)
    genTxConfigs[ipId].seed2      = random.randint(1,2**31-1)

    # Reduce remaining pool of throughput
    rxSrcs[switchConfig.ingPortConfigs[ipId].luEntries[0].egrPortId] -= 1
    rxThroughputs[switchConfig.ingPortConfigs[ipId].luEntries[0].egrPortId] -= genTxConfigs[ipId].txRateGbps

  return genTxConfigs

#############################################
# Expectation Models
#############################################
# Each ingress port of the DBE switch has a packet generator attached to it.
# The DBE switch is configured to forward streams to some number of egress ports either explicitly or implicitly (broadcast/snoop)
# This function determines how the packets presented to the ingress ports are forwarded to egress ports.
def getIngEgrExpectations(dut,
                          genStreamStats:list[dict[StreamStats]],
                          switch:Switch, switchConfig:SwitchConfig)->tuple[list[StreamStats],list[StreamStats]]:

  # The packetizer is connected to ingPortId = 0 for this test
  switchModel = DbeSwitchModel(switchConfig, switch.numPorts, switch.ingAllowed, switch.egrAllowed, switch.hairpinAllowed)
  # Use the StreamStats dictionary from the generator to run against Ingress Port 0's Classifier
  ingStreamStats = [None] * switch.numPorts
  for ipId in range(switch.numPorts):
    switchModel.runIngressPort(ipId, genStreamStats[ipId])
    ingStreamStats[ipId] = switchModel.getIngPortStats(ipId, ingClockRateMHz=(400.0+5.0*ipId))
    #print(f"Ingress Port {ipId} Stats")
    #print(str(ingStreamStats[ipId]))

  egrStreamStats = [None] * switch.numPorts
  for epId in range(switch.numPorts):
    egrStreamStats[epId] = switchModel.getEgrPortStats(epId, egrClockRateMHz=(400.0+5.0*epId))
    #print(f"Egress Port {ipId} Stats")
    #print(str(egrStreamStats[epId]))

  return (ingStreamStats, egrStreamStats)

# Notify the analyzers how many packets to expect for now.
# Ideally, the analyzers should run for a set amount of time so they don't stop as soon as they get the right answer.
async def prepareTbTxConfig(dut, genTxConfigs:list[TbGenTxConfig]):
  # Config shared amongst the generators
  dut.i_sop_seg_mode.value    = 1 # 1 --> Random SOP location

  dut.i_frame_len_min.value   = 129
  dut.i_frame_len_max.value   = 2000

  # Generator-specific config
  for ipId in range(len(genTxConfigs)):
    if(genTxConfigs[ipId].txErrors!=0):
      errInjectModeSignal = getattr(dut, f"i_gen{ipId}_tx_err_inject_mode")
      errInjectModeSignal.value = 2 # 2 --> Explicit error via error/abort port

      errInjectCntSignal = getattr(dut, f"i_gen{ipId}_tx_err_inject_cnt")
      errInjectCntSignal.value = genTxConfigs[ipId].txErrors
    else:
      errInjectModeSignal = getattr(dut, f"i_gen{ipId}_tx_err_inject_mode")
      errInjectModeSignal.value = 0 # 0 --> No TX errors

      errInjectCntSignal = getattr(dut, f"i_gen{ipId}_tx_err_inject_cnt")
      errInjectCntSignal.value = 0

    txSeed1Signal = getattr(dut, f"i_gen{ipId}_tx_seed1")
    txSeed1Signal.value = genTxConfigs[ipId].seed1

    txSeed2Signal = getattr(dut, f"i_gen{ipId}_tx_seed2")
    txSeed2Signal.value = genTxConfigs[ipId].seed2

    txPktsSignal = getattr(dut, f"i_gen{ipId}_tx_pkts")
    txPktsSignal.value = genTxConfigs[ipId].txPkts

    txRateGbpsSignal = getattr(dut, f"i_gen{ipId}_tx_rate_gbps")
    txRateGbpsSignal.value = genTxConfigs[ipId].txRateGbps

# Notify the analyzers how many packets to expect for now.
# Ideally, the analyzers should run for a set amount of time so they don't stop as soon as they get the right answer.
async def prepareTbRxConfig(dut, egrStreamStats:list[StreamStats]):
  # Drive the expectations
  for epId in range(len(egrStreamStats)):
    rxPktsSignal = getattr(dut, f"i_ana{epId}_rx_pkts")
    rxPktsSignal.value = egrStreamStats[epId].pkts

#############################################
# Validation
#############################################
# Verify the analyzers stats match expectations
async def checkTestResults(dut,
                           genTxConfigs:list[TbGenTxConfig],
                           switchConfig:SwitchConfig,
                           switch:Switch,
                           ingStreamStats:list[StreamStats],
                           egrStreamStats:list[StreamStats]):
  error = False
  errorStr = "TB Errors:\n"

  #####################
  # Ingress Ports
  #####################
  egrDrops = [0] * switch.numPorts
  for ipId in range(len(ingStreamStats)):
    # Need reverse mapping of how many packets should be dropped in the egress port
    # As we iterate through the ingress ports, collect stats on egress ports too
    if(switch.ingAllowed[ipId]==1):
      # Ingress Allowed so drops show up on egress port
      egrDrops[switchConfig.ingPortConfigs[ipId].luEntries[0].egrPortId] += genTxConfigs[ipId].txErrors

    if(switch.ingPorts[ipId].portStats.getPortPkts() != ingStreamStats[ipId].pkts):
      error = True
      errorStr += f"DBE Switch Ingress Port {ipId} expected {ingStreamStats[ipId].pkts} pkts but received {switch.ingPorts[ipId].portStats.getPortPkts()} pkts instead.\n"

    if(switch.ingPorts[ipId].portStats.getPortBytes() != ingStreamStats[ipId].bytes):
      error = True
      errorStr += f"DBE Switch Ingress Port {ipId} expected {ingStreamStats[ipId].bytes} bytes but received {switch.ingPorts[ipId].portStats.getPortBytes()} bytes instead.\n"

    if(switch.ingPorts[ipId].portStats.getPortDrops() != ingStreamStats[ipId].drops):
      error = True
      errorStr += f"DBE Switch Ingress Port {ipId} expected {ingStreamStats[ipId].drops} drops but received {switch.ingPorts[ipId].portStats.getPortDrops()} drops instead.\n"

  #####################
  # Egress Ports
  #####################
  for epId in range(len(egrStreamStats)):
    if(switch.egrPorts[epId].portStats.getPortPkts() != egrStreamStats[epId].pkts):
      error = True
      errorStr += f"DBE Switch Egress Port {epId} expected {egrStreamStats[epId].pkts} pkts but received {switch.egrPorts[epId].portStats.getPortPkts()} pkts instead.\n"

    if(switch.egrPorts[epId].portStats.getPortBytes() != egrStreamStats[epId].bytes):
      error = True
      errorStr += f"DBE Switch Egress Port {epId} expected {egrStreamStats[epId].bytes} bytes but received {switch.egrPorts[epId].portStats.getPortBytes()} bytes instead.\n"

    if(switch.egrPorts[epId].portStats.getPortDrops() != egrStreamStats[epId].drops):
      error = True
      errorStr += f"DBE Switch Egress Port {epId} expected {egrStreamStats[epId].drops} drops but received {switch.egrPorts[epId].portStats.getPortDrops()} drops instead.\n"

    egrPortError = await cocotb.external(switch.egrPorts[epId].anyErrors)()
    if(egrPortError):
      error = True
      errorStr += f"DBE Switch Egress Port epId had errors.\n"
      errorStr += await cocotb.external(switch.egrPorts[epId].getErrorStatusInfo)()


  #####################
  # Analyzers
  #####################
  for epId in range(len(egrStreamStats)):
    if(getattr(dut, f"o_ana{epId}_rx_pkts").value != egrStreamStats[epId].pkts):
      error = True
      errorStr += f"Analyzer {epId} expected {egrStreamStats[epId].pkts} pkts but received {getattr(dut, f"o_ana{epId}_rx_pkts").value} pkts instead.\n"

    if(getattr(dut, f"o_ana{epId}_rx_bytes").value != egrStreamStats[epId].bytes):
      error = True
      errorStr += f"Analyzer {epId} expected {egrStreamStats[epId].bytes} bytes but received {getattr(dut, f"o_ana{epId}_rx_bytes").value} bytes instead.\n"

    # StreamStats have default min/max values; only check if expecting packets in the first place
    if(egrStreamStats[epId].pkts!=0):
      if(getattr(dut, f"o_ana{epId}_rx_min").value != egrStreamStats[epId].pktSizeMin):
        error = True
        errorStr += f"Analyzer {epId} expected minimum packet size of {egrStreamStats[epId].pktSizeMin} bytes but smallest packet was actually {getattr(dut, f"o_ana{epId}_rx_min").value} bytes instead.\n"

      if(getattr(dut, f"o_ana{epId}_rx_max").value != egrStreamStats[epId].pktSizeMax):
        error = True
        errorStr += f"Analyzer {epId} expected maximum packet size of {egrStreamStats[epId].pktSizeMax} bytes but largest packet was actually {getattr(dut, f"o_ana{epId}_rx_max").value} bytes instead.\n"

    if(getattr(dut, f"o_ana{epId}_rx_errs").value != 0):
      error = True
      errorStr += f"Analyzer {epId} expected 0 RX errors but got {getattr(dut, f"o_ana{epId}_rx_errs").value} errors instead.\n"

    if(getattr(dut, f"o_ana{epId}_rx_lat_errs").value != 0):
      error = True
      errorStr += f"Analyzer {epId} expected 0 latency errors but got {getattr(dut, f"o_ana{epId}_rx_lat_errs").value} errors instead.\n"

    if(getattr(dut, f"o_ana{epId}_rx_fcs_errs").value != 0):
      error = True
      errorStr += f"Analyzer {epId} expected 0 FCS errors but got {getattr(dut, f"o_ana{epId}_rx_fcs_errs").value} errors instead.\n"

  assert (not error), errorStr

#############################################
# Test
#############################################
async def switchTest(dut, enableDebug:bool):
  # Setup root-level logging provided by cocotb
  dut._log.setLevel(logging.INFO)

  numPorts = 4
  switchConfig = getTestSwitchConfig(dut, numPorts)
  genTxConfigs = getGeneratorTxConfig(dut, switchConfig)

  # Report Testbench Configuration
  tbConfigStr   = f"-------------------\n"
  tbConfigStr  += f"Testbench Config\n"
  tbConfigStr  += f"-------------------\n"
  for ipId in range(len(switchConfig.ingPortConfigs)):
    tbConfigStr += f"Generator {ipId} Tx Config:\n"
    tbConfigStr += str(genTxConfigs[ipId])
    tbConfigStr += f"Mapping Switch Ingress Port {ipId} to Egress Port {switchConfig.ingPortConfigs[ipId].luEntries[0].egrPortId}\n"

  dut._log.info(tbConfigStr)

  # Define the components necessary for this testbench
  # Setup the AXI bus
  switch_aximm = AxiLiteMaster(AxiLiteBus.from_prefix(entity=dut, prefix="switch_aximm"), dut.axi_clk, dut.switch_aximm_reset)
  switch_aximm.write_if.log.setLevel(logging.WARN)
  switch_aximm.read_if.log.setLevel(logging.WARN)

  # Create a session, fpga, and core (DBE Switch) for this testbench
  tbAddrBits = math.ceil(math.log(switch_mm.DBE_SWITCH_SIZE,2))
  tbRegWdith = 32
  switchSession = CocotbAxiLiteSession(switch_aximm, tbAddrBits)
  dutPyIf = CocotbCoreInterface(switchSession, tbAddrBits, tbRegWdith) # Only really needed so the Switch class can get read/write functions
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

  ## Finalize the configuration of the Switch.
  ## Ideally, this would occur in __init__ or be run by DbeFpga.py.
  ## The sequencing of when things seem to become available
  ## to cocotb makes it difficult to accomplish via __init__.
  ## For stand-alone testing, DbeFpga.py isn't available
  #await cocotb.external(dbeSwitchCore._initFromConfig)()

  dbeSwitchCore = await cocotb.external(Switch)(switchAddrOffset=0, fpgaWrFunction=dutPyIf.write, fpgaRdFunction=dutPyIf.read)
  dutPyIf.addCore("switch", dbeSwitchCore)


  # Each ingress port of the DBE switch has a packet generator attached to it.
  # Each generates a fixed number of packets.
  # The generators themselves are responsible for determining packet sizes sent and other packet characteristics.
  # Start by finding out how many packets the analyzers should expected based on the switch config.
  # Only fill in minimum number of stats with faux values to prevent exceptions
  # Remove errored packets from the model FIRST since the model does not track packet errors
  # Later, use the real TX stats from the TB to reanalyze RX expectations
  genStreamStats = [None] * dbeSwitchCore.numPorts
  for ipId in range(dbeSwitchCore.numPorts):
    genStreamStats[ipId] = {ipId:StreamStats(streamId=ipId, clockRateMHz=(400.0+5.0*ipId))}
    genStreamStats[ipId][ipId].pkts       = genTxConfigs[ipId].txPkts
    genStreamStats[ipId][ipId].errs       = genTxConfigs[ipId].txErrors

  ingStreamStats, egrStreamStats = getIngEgrExpectations(dut,
                                                         genStreamStats,
                                                         switch=dbeSwitchCore, switchConfig=switchConfig)

  # Ideally, the analyzers would run for a set amount of time so they don't stop as soon as they get the right answer.
  # For now, notify the analyzers how many packets to expect
  await prepareTbTxConfig(dut, genTxConfigs)
  await prepareTbRxConfig(dut, egrStreamStats)

  dut._log.info("Configuring DBE Switch")
  await cocotb.external(dbeSwitchCore.configAll)(switchConfig)
  dut._log.info("Done configuring DBE Switch")
  await configDone(dut, True)

  # Wait for generators/analyzers to finish
  dut._log.info("Starting Generators and Analyzers.")
  await tbTestDone(dut) 
  dut._log.info("Generators and Analyzers Finished! Checking results.")

  # Update our expectations based on what was actually transmitted by the generators
  for ipId in range(dbeSwitchCore.numPorts):
    o_gen_tx_bytes     = getattr(dut, f"o_gen{ipId}_tx_bytes")
    o_gen_tx_err_bytes = getattr(dut, f"o_gen{ipId}_tx_err_bytes")
    o_gen_tx_ok_min    = getattr(dut, f"o_gen{ipId}_tx_ok_min")
    o_gen_tx_ok_max    = getattr(dut, f"o_gen{ipId}_tx_ok_max")
    genStreamStats[ipId][ipId].pkts       = genTxConfigs[ipId].txPkts
    genStreamStats[ipId][ipId].bytes      = int(o_gen_tx_bytes.value)
    genStreamStats[ipId][ipId].errs       = genTxConfigs[ipId].txErrors
    genStreamStats[ipId][ipId].errBytes   = int(o_gen_tx_err_bytes.value)
    genStreamStats[ipId][ipId].pktSizeMin = int(o_gen_tx_ok_min.value)
    genStreamStats[ipId][ipId].pktSizeMax = int(o_gen_tx_ok_max.value)

  # Run the model again to update outputs based on switch config
  ingStreamStats, egrStreamStats = getIngEgrExpectations(dut,
                                                         genStreamStats,
                                                         switch=dbeSwitchCore, switchConfig=switchConfig)

  ## We now have accurate expectaions for egress ports
  ## Repair ingress expectations after pre-filtering aborted packets (used to check ing eth_stats against expectations) 
  #for ipId in range(dbeSwitchCore.numPorts):
  #  ingStreamStats[ipId].pkts  = genTxConfigs[ipId].txPkts
  #  ingStreamStats[ipId].bytes = getattr(dut, f"o_gen{ipId}_tx_bytes").value

  # Check the Switch Port Stats
  portStatsStr = await cocotb.external(dbeSwitchCore.getIngPortStatsInfo)()
  dut._log.info(portStatsStr)
  portStatsStr = await cocotb.external(dbeSwitchCore.getEgrPortStatsInfo)()
  dut._log.info(portStatsStr)

  # Check results!
  await checkTestResults(dut,
                         genTxConfigs,
                         switchConfig,
                         dbeSwitchCore,
                         ingStreamStats,
                         egrStreamStats)

  cocotb.pass_test("Test passed.")


parameterize_test(switchTest,
                  f"Undersubscribed",
                  False) # enableDebug

set_top_level(top_level="dbe_switch_cocotb_1_0", top_level_type="entity", top_level_library="siriushdl")
