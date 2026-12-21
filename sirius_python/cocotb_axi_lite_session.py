##################################################################################
# AXI-Lite session for the register drivers of dbe_ip_utils in cocotb testbenches
#
# dbe_ip_utils has a session of its own for this (dbe_ip_utils.sessions.cocotb_sessions), written
# for cocotb 1: it uses cocotb.function, which cocotb 2 does not have. This one does the same with
# cocotb 2.
#
# The drivers are ordinary Python functions that call write and read. A cocotb test runs them with
# "await bridge(function)(arguments)"; write and read then wait for the bus of the simulation.
##################################################################################
# Copyright (C) 2026 Associated Universities, Inc. Washington DC, USA.
# Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
##################################################################################
from cocotb.task import resume
from cocotbext.axi import AxiLiteMaster
from dbe_ip_utils.sessions.session import Session


class CocotbAxiLiteSession(Session):
  def __init__(self, axiBus: AxiLiteMaster, addrBits: int):
    Session.__init__(self)
    self.addrBits = addrBits
    self.axiBus = axiBus
    self.supportedOpWidths = [32]

  def _check_width(self, name: str, width: int):
    if width not in self.supportedOpWidths:
      raise ValueError(f"{name}={width} not supported by AxiLite session; it only supports {self.supportedOpWidths}")

  @resume
  async def write(self, wrAddr: int, wrData: int, wrWidth: int):
    self._check_width("wrWidth", wrWidth)
    self.debugRdWr(f"wr @ {wrAddr:#0{self.addrBits // 4 + 2}X} = {wrData:#0{wrWidth // 4 + 2}X}")
    await self.axiBus.write(wrAddr, wrData.to_bytes(length=4, byteorder="little", signed=False))

  @resume
  async def read(self, rdAddr: int, rdWidth: int) -> int:
    self._check_width("rdWidth", rdWidth)
    rdData = await self.axiBus.read(rdAddr, length=4)
    rdDataInt = int.from_bytes(rdData.data, "little")
    self.debugRdWr(f"rd @ {rdAddr:#0{self.addrBits // 4 + 2}X} = {rdDataInt:#0{rdWidth // 4 + 2}X}")
    return rdDataInt
