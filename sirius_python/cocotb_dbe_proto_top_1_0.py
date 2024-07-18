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
from sirius_hdl_coco_helpers_1_0 import reset_dut, read_axi_int,write_axi_int,release_axi_reset,read_axif_bank,write_axif_bank


@cocotb.coroutine
async def dbe_top_test(dut):
    raise TestSuccess("Test Not Implemented!")

parameterize_test(dbe_top_test,"Basic_Streaming")
set_top_level(top_level="dbe_proto_top_intel_demo_cocotb_1_0", top_level_type="entity", top_level_library="siriushdl")


