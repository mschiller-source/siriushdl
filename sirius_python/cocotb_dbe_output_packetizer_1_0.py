##################################################################################
#
##################################################################################
# Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
# Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
##################################################################################
import cocotb, logging
from vcst.utils import set_top_level,parameterize_test
from cocotb.result import TestSuccess, TestFailure
from cocotb.triggers import RisingEdge
from cocotbext.axi import AxiLiteBus, AxiLiteMaster
from sirius_hdl_coco_helpers_1_0 import reset_dut, write_axi_int, read_axi_int
from dbe_ip_utils.driver_utils.object_logging import LoggedObjectManager, LoggedObject
from dbe_ip_utils.sessions.cocotb_sessions import CocotbAxiLiteSession
from dbe_ip_utils.fpgas.cocotb_fpga import CocotbDut
from dbe_ip_utils.cores.output_packetizer import *
from sirius_mmap import dbe_output_packetizer_consts as gen_mm

#############################################
# Sequencing
#############################################
# Function to declare that config via AXIMM is not done
async def configProgress(dut, done:bool):
  if(done):
    dut.i_aximm_config_done.value = 1
  else:
    dut.i_aximm_config_done.value = 0

# Function to wait for the tb o_init_done signal to be asserted
async def tbInitDone(dut):
  await RisingEdge(dut.o_init_done)

# Function to wait for the tb o_test_done signal to be asserted
async def tbTestDone(dut):
  await RisingEdge(dut.o_test_done)

#############################################
# Test
#############################################
@cocotb.coroutine
async def packetGenTest(dut, genConfig:OutputPacketizerConfig, enableDebug:bool):
  # Setup root-level logging provided by cocotb
  dut._log.setLevel(logging.INFO)

  # Define the components necessary for this testbench
  # Setup the AXI bus
  aximm = AxiLiteMaster(AxiLiteBus.from_prefix(entity=dut, prefix="aximm"), dut.axi_clk, dut.aximm_reset)
  aximm.write_if.log.setLevel(logging.WARN)
  aximm.read_if.log.setLevel(logging.WARN)

  # Create a session, fpga, and core (DUT) for this testbench
  # Use dutPyIf object to interact with the 
  dutCore = OutputPacketizer(outputPacketizerAddrOffset=0, fpgaWrFunction=None, fpgaRdFunction=None, generatorId=0)
  session = CocotbAxiLiteSession(aximm, dutCore.coreAddrBits)
  dutPyIf = CocotbDut(session, dutCore)
  if(enableDebug):
    LoggedObjectManager.enableDebugging(LoggedObject.DEBUG_CALLS)
    LoggedObjectManager.enableDebugging(LoggedObject.DEBUG_RDS_WRS)
    LoggedObjectManager.enableDebugging(LoggedObject.DEBUG_MSGS)

  # Immediately init all the signals the cocctb portion of the test is responsible for 
  await configProgress(dut,done=False)

  # Wait for TB to finish initing first
  dut._log.info("Waiting for Testbench to init")
  await tbInitDone(dut)

  # Release aximm_reset
  await reset_dut(resetsig=dut.aximm_reset,clksig=dut.axi_clk, duration_ns=500)

  dut._log.info("Configuring Output Packetizer")
  await configProgress(dut, False)
  await cocotb.external(dutPyIf.dut.configAll)(genConfig)
  await configProgress(dut, True)
  dut._log.info("Done configuring Output Packetizer")

  dut._log.info("Starting Generator and Analyzer")

  await tbTestDone(dut) 
  raise TestSuccess("Test passed.")


numEgressPortsInTest = 2
numStreamsInTest = 64

genConfig = OutputPacketizerConfig()

# Initialize the config structure
for egressPort in range(numEgressPortsInTest):
  genConfig.addEgressPortConfig(EgressPortConfig())

  # Populate egress port config
  genConfig.egressPortConfigs[egressPort].portId           = egressPort
  genConfig.egressPortConfigs[egressPort].macDa            = int(f"0x7E012345678{egressPort}",16)
  genConfig.egressPortConfigs[egressPort].macSa            = int(f"0x7E9ABCDEF10{egressPort}",16)
  genConfig.egressPortConfigs[egressPort].numVlans         = egressPort
  genConfig.egressPortConfigs[egressPort].vlan1.tpid       = 0x8100
  genConfig.egressPortConfigs[egressPort].vlan1.pbit       = 7
  genConfig.egressPortConfigs[egressPort].vlan1.dei        = 0
  genConfig.egressPortConfigs[egressPort].vlan1.vid        = int(f"0x10{egressPort}",16)
  genConfig.egressPortConfigs[egressPort].vlan2.tpid       = 0x0
  genConfig.egressPortConfigs[egressPort].vlan2.pbit       = 0
  genConfig.egressPortConfigs[egressPort].vlan2.dei        = 0
  genConfig.egressPortConfigs[egressPort].vlan2.vid        = 0x0
  genConfig.egressPortConfigs[egressPort].etype            = 0x0800 # IPv4
  genConfig.egressPortConfigs[egressPort].dscp             = 0
  genConfig.egressPortConfigs[egressPort].ipv4Sa.ipAddrStr = f"192.168.1.{egressPort}"
  genConfig.egressPortConfigs[egressPort].udpDp            = 0
  genConfig.egressPortConfigs[egressPort].udpSp            = 0
  genConfig.egressPortConfigs[egressPort].txRate           = 0

# Initialize the config structure
for stream in range(numStreamsInTest):
  genConfig.addStreamConfig(StreamConfig())
  # Populate stream config
  genConfig.streamConfigs[stream].streamValid          = 1
  genConfig.streamConfigs[stream].streamId             = stream
  genConfig.streamConfigs[stream].ipv4Da.ipAddrStr     = f"192.168.2.{stream}"
  genConfig.streamConfigs[stream].udpDp                = 0
  genConfig.streamConfigs[stream].udpSp                = 0
  # Total number of streams shared between clients so keep first half of streams aligned with size used by second half of streams
  genConfig.streamConfigs[stream].pktSize              = 1000 + 100 * (stream % (numStreamsInTest//2))
  genConfig.streamConfigs[stream].txRate               = 0
  genConfig.streamConfigs[stream].egrPortId            = stream % numEgressPortsInTest
  genConfig.streamConfigs[stream].broadcast            = 0
  genConfig.streamConfigs[stream].snoop                = 0



parameterize_test(packetGenTest,"PacketGeneratorTest_Basic", genConfig, False)

set_top_level(top_level="dbe_output_packetizer_cocotb_1_0", top_level_type="entity", top_level_library="siriushdl")


