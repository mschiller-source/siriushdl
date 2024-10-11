# cocotb_jesd_ti_jmode30_1_0.py (extended)
import typing
import cocotb
from vcst.utils import set_top_level, parameterize_test
from cocotb.result import TestSuccess, TestFailure
from cocotb.triggers import FallingEdge, RisingEdge,Timer,First,with_timeout
from cocotb.clock import Clock
from cocotbext.axi import AxiStreamBus,AxiBus,AxiLiteBus, AxiLiteMaster,AxiMaster,AxiRam,AxiStreamSource
import os
import numpy as np
import math
import jesd_mode30_bfm_1_0 as jesd_bfm
from decimal import Decimal
from dataclasses import dataclass
import sys
import copy
from sirius_hdl_coco_helpers_1_0 import reset_dut, read_axi_int,write_axi_int,release_axi_reset,read_axif_bank,write_axif_bank,verify_fpga_version
import logging
# signals we need to monitor
# o_jesd_pllreset
# o_j204_phy_reset

# signals we need to drive:

# i_aximm_reset
# i_ddra_reset


# JESD interface
#----------------
# i_j204_datalane<N>
# i_j204_phy_data_ready
# i_lane_lock_to_ref
# i_lane_lock_to_data
# i_sys_ref

@cocotb.coroutine
async def dbe_top_test(dut):
    dut.i_j204_datalane0.value=0
    dut.i_j204_datalane1.value=0
    dut.i_j204_datalane2.value=0
    dut.i_j204_datalane3.value=0
    dut.i_j204_datalane4.value=0
    dut.i_j204_datalane5.value=0
    dut.i_j204_datalane6.value=0
    dut.i_j204_datalane7.value=0
    dut.i_j204_datalane8.value=0
    dut.i_j204_datalane9.value=0
    dut.i_j204_datalane10.value=0
    dut.i_j204_datalane11.value=0
    dut.i_j204_datalane12.value=0
    dut.i_j204_datalane13.value=0
    dut.i_j204_datalane14.value=0
    dut.i_j204_datalane15.value=0
    dut.i_lane_lock_to_ref.value=0
    dut.i_lane_lock_to_data.value=0
    dut.i_j204_phy_data_ready.value=0
    dut.i_sys_ref.value=0

    axil_master = AxiLiteMaster(AxiLiteBus.from_prefix(entity=dut, prefix="aximml"),
                                dut.aximm_clk,
                                dut.i_aximm_reset)
    
    #axif_master = AxiMaster(AxiBus.from_prefix(dut, "aximmf"), dut.aximm_clk, dut.uut.i_aximm_reset)
    ddra_mem = AxiRam(bus=AxiBus.from_prefix(dut,"ddra"),clock=dut.ddra_clock,reset=dut.uut.i_ddra_reset,size=2**33)
    axil_master.write_if.log.setLevel(logging.WARNING) # type: ignore
    axil_master.read_if.log.setLevel(logging.WARNING) # type: ignore
    ddra_mem.write_if.log.setLevel(logging.WARNING) # type: ignore
    ddra_mem.read_if.log.setLevel(logging.WARNING) # type: ignore
    
    cocotb.start_soon(reset_dut(resetsig=dut.i_aximm_reset,clksig=dut.aximm_clk_delay, duration_ns=1000))
    cocotb.start_soon(reset_dut(resetsig=dut.i_ddra_reset,clksig=dut.ddra_clock, duration_ns=2000))
    await FallingEdge(dut.i_ddra_reset)
    await Timer(time=Decimal(value=1500), units="ns")
    

    # some blocks have their own reset which we probably should release
    dut._log.info(f"Releasing DC Resets")
    await release_axi_reset(axil_master,dut.ctb_dc_reset_reg_addr.value,dut)
    dut._log.info(f"Releasing NCI Resets")
    await release_axi_reset(axil_master,dut.ctb_nci_reset_reg_addr.value,dut)
    # the fifo flags has a reset bit in bit 31, release it.
    await write_axi_int(axil_master,dut.ctb_nci_fifo_flags_addr.value,0x80000000)
    dut._log.info(f"Releasing FFT Resets")
    await release_axi_reset(axil_master,dut.ctb_fft_reset_reg_addr.value,dut)
    dut._log.info(f"Releasing Input Processor Resets")
    await release_axi_reset(axil_master,dut.ctb_inputproc_reset_reg_addr.value,dut)    

    # Verify FPGA Versions
    await verify_fpga_version(axil_master,dut)
    
    raise TestSuccess("Test Not Implemented!")

parameterize_test(dbe_top_test,"Basic_Streaming")
set_top_level(top_level="dbe_proto_top_intel_demo_cocotb_1_0", top_level_type="entity", top_level_library="siriushdl")


