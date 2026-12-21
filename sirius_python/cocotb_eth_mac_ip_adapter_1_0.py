##################################################################################
#
##################################################################################
# Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
# Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
##################################################################################
import cocotb, logging, math
from vcst.utils import set_top_level
from sirius_python.sirius_hdl_coco_helpers_1_0 import parameterize_test
from cocotb.task import bridge
from cocotb.triggers import RisingEdge, Timer
from cocotbext.axi import AxiLiteBus, AxiLiteMaster
from sirius_hdl_coco_helpers_1_0 import reset_dut, write_axi_int, read_axi_int
from dbe_ip_utils.driver_utils.object_logging import LoggedObjectManager, LoggedObject
from cocotb_axi_lite_session import CocotbAxiLiteSession
from dbe_ip_utils.fpgas.cocotb_fpga import CocotbCoreInterface
from dbe_ip_utils.cores.core import Core
from dbe_ip_utils.cores.ethernet import EthernetMacIpAdapter
from dbe_ip_utils.dbe_mmap import eth_mac_ip_adapter_consts as eth_adapter_mm
    
#############################################
# Sequencing
#############################################
# Function to quickly drive all signals cocotb is responsible for at the start of the test
async def initTbSignals(dut):
  dut.i_aximm_config_done.value = 0

# Function to wait for the tb o_init_done signal to be asserted
async def tbInitDone(dut):
  while dut.o_init_done.value!=1:
    await Timer(10, unit='ns')

# Function to declare that config via AXIMM is not done
async def configDone(dut, done:bool):
  if(done):
    dut.i_aximm_config_done.value = 1
  else:
    dut.i_aximm_config_done.value = 0

# Function to wait for the tb o_config_req signal to be asserted
async def waitForConfigReq(dut):
  while dut.o_config_req.value!=1:
    await Timer(10, unit='ns')

# Function to wait for the tb o_config_req signal to be asserted
async def waitForConfigAck(dut):
  while dut.o_config_req.value!=0:
    await Timer(10, unit='ns')

# Function to wait for the tb o_test_case_done signal to be asserted
async def tbTestCaseDone(dut):
  while dut.o_test_case_done.value!=1:
    await Timer(10, unit='ns')
  

#############################################
# Configuration
#############################################
async def resetMacIp(dut, dutCore:Core):
  dut._log.info("Resetting MAC IP")
  await bridge(dutCore.applyEthernetMacIpGlobalReset)()
  await bridge(dutCore.applyEthernetMacIpTxReset)()
  await bridge(dutCore.applyEthernetMacIpRxReset)()

  dut._log.info("Checking for MAC IP Reset ACK_Ns")
  ackNStatus = await bridge(dutCore.getIpResetAckNStatus)()
  # We want the ACK_Ns to all be '0' so keep checking while any of them are '1'
  #   resetAckN[0] --> global reset ack_n
  #   resetAckN[1] --> tx reset ack_n
  #   resetAckN[2] --> rx reset ack_n
  while any(ackNStatus):
    ackNStatus = await bridge(dutCore.getIpResetAckNStatus)()
    await Timer(10, unit='ns')

  dut._log.info("MAC IP Acknowledged Resets")
  dut._log.info("Releasing MAC IP resets")
  await bridge(dutCore.releaseEthernetMacIpGlobalReset)()
  await bridge(dutCore.releaseEthernetMacIpTxReset)()
  await bridge(dutCore.releaseEthernetMacIpRxReset)()
  # Reset 4 = the MAC TX clock domain of the adapter, which holds the bus registers (g_*_seg_bus_if_regs).
  # EthernetMacIpAdapter has no function of its own for it.
  await bridge(dutCore.axiResets.releaseReset)(4)

  dut._log.info("Waiting for MAC IP TX to initialize")
  txInitStatus = await bridge(dutCore.getIpTxInitStatus)()
  # We want the txInitStatus to all be '1' so keep checking while any of them are '0'
  #   txInitStatus[0] --> sys PLL locked
  #   txInitStatus[1] --> TX PLL locked
  #   txInitStatus[2] --> TX Lanes stable
  while not all(txInitStatus):
    txInitStatus = await bridge(dutCore.getIpTxInitStatus)()
    await Timer(10, unit='ns')
  dut._log.info("MAC IP TX initialized")

  dut._log.info("Waiting for MAC IP RX to initialize")
  rxInitStatus = await bridge(dutCore.getIpRxInitStatus)()
  # We want the rxInitStatus to all be '1' so keep checking while any of them are '0'
  #   rxInitStatus[0] --> RX CDR PLL locked
  #   rxInitStatus[1] --> RX block lock
  #   rxInitStatus[2] --> RX AM lock
  #   rxInitStatus[3] --> RX PCS fully aligned
  #   rxInitStatus[4] --> RX PCS ready
  while not all(rxInitStatus):
    rxInitStatus = await bridge(dutCore.getIpRxInitStatus)()
    await Timer(10, unit='ns')
  dut._log.info("MAC IP RX initialized")


#############################################
# Test
#############################################
async def ethernetMacIpAdapterTest(dut, enableDebug:bool):
  # Setup root-level logging provided by cocotb
  dut._log.setLevel(logging.INFO)

  # Define the components necessary for this testbench
  # Setup the AXI buses
  adapter_aximm = AxiLiteMaster(AxiLiteBus.from_prefix(entity=dut, prefix="adapter_aximm"), dut.aximm_clk, dut.adapter_aximm_reset)
  adapter_aximm.write_if.log.setLevel(logging.WARN)
  adapter_aximm.read_if.log.setLevel(logging.WARN)

  # Create a session, fpga, and core (DUT) for this testbench
  # Use dutPyIf object to interact with the output packetizer
  dutAddrBits = math.ceil(math.log(eth_adapter_mm.ETH_MAC_IP_ADAPTER_SIZE, 2))
  dutRegWidth = 32
  adapterSession = CocotbAxiLiteSession(adapter_aximm, dutAddrBits)
  dutPyIf = CocotbCoreInterface(adapterSession, dutAddrBits, dutRegWidth)
  dutCore = EthernetMacIpAdapter(ethMacAddrOffset=0, fpgaWrFunction=dutPyIf.write, fpgaRdFunction=dutPyIf.read)

  if(enableDebug):
    LoggedObjectManager.enableDebugging(LoggedObject.DEBUG_CALLS)
    LoggedObjectManager.enableDebugging(LoggedObject.DEBUG_RDS_WRS)
    LoggedObjectManager.enableDebugging(LoggedObject.DEBUG_MSGS)

  # Immediately init all the signals the cocotb portion of the test is responsible for 
  await initTbSignals(dut)

  # Wait for VHDL-portion of TB to be in a stable state
  await tbInitDone(dut)

  # Release aximm_resets
  await reset_dut(resetsig=dut.adapter_aximm_reset,clksig=dut.aximm_clk, duration_ns=500)

  testDone = False
  while not testDone:
    # Wait for TB to finish initing first
    dut._log.info("Waiting for test case to init")
    await waitForConfigReq(dut)

    # Reset the MAC IP
    await resetMacIp(dut, dutCore)

    dut._log.info("Enabling MAC IP Adapter TX/RX")
    await bridge(dutCore.enableMacPort)()

    await configDone(dut, True)
    await waitForConfigAck(dut)
    # Immediately deassert configDone so the next test case doesn't prematurely fire
    await configDone(dut, False)

    dut._log.info("Waiting for test case to finish")

    # Wait for the test case to be done
    await tbTestCaseDone(dut)

    if(dut.o_test_done.value==1):
      # VHDL-portion of test has exhausted its test-cases
      testDone = True

    await configDone(dut, False)

  # The VHDL-portion of test will assert with an error/failure if the expectations weren't met
  # If we've made it this far the test was a success
  cocotb.pass_test("Test passed.")

parameterize_test(ethernetMacIpAdapterTest,"EthernetMacIpAdapter_All", False)
set_top_level(top_level="tb_eth_mac_ip_adapter_1_0", top_level_type="entity", top_level_library="siriushdl")


