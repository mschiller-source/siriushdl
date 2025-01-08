#--------------------------------------------------------------------------------
#--
#-- Unit name:  tb_aximm_fifo_fpga_to_sw_1_0.py
#-- Created by: Matthew Schiller
#-- Description: Vunit Testbench for Fifo to sw block
#
#--------------------------------------------------------------------------------
#--Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
#-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
#--------------------------------------------------------------------------------
from vunit import VUnit
def tb_aximm_fifo_fpga_to_sw_1_0_setup(ui):
  testbench=ui.test_bench("tb_aximm_fifo_fpga_to_sw_1_0")
  #testbench.set_attribute(".noquestafree","true")  # these tests for have issues in free questa, so only run them in other tools
  #testbench.set_attribute(".licquestaonly","true")
  testbench.add_config(name="ASyncTlastWait32",generics=dict(g_data_length=32,g_use_async_fifo=True,g_prevent_fifo_writes_until_tlast=True))
  testbench.add_config(name="ASyncNoTlastWait32",generics=dict(g_data_length=32,g_use_async_fifo=True,g_prevent_fifo_writes_until_tlast=False))
  testbench.add_config(name="SyncTlastWait32",generics=dict(g_data_length=32,g_use_async_fifo=False,g_prevent_fifo_writes_until_tlast=True))
  testbench.add_config(name="SyncNoTlastWait32",generics=dict(g_data_length=32,g_use_async_fifo=False,g_prevent_fifo_writes_until_tlast=False))
  testbench.add_config(name="ASyncTlastWait64",generics=dict(g_data_length=64,g_use_async_fifo=True,g_prevent_fifo_writes_until_tlast=True))
  testbench.add_config(name="ASyncNoTlastWait64",generics=dict(g_data_length=64,g_use_async_fifo=True,g_prevent_fifo_writes_until_tlast=False))
  testbench.add_config(name="SyncTlastWait64",generics=dict(g_data_length=64,g_use_async_fifo=False,g_prevent_fifo_writes_until_tlast=True))
  testbench.add_config(name="SyncNoTlastWait64",generics=dict(g_data_length=64,g_use_async_fifo=False,g_prevent_fifo_writes_until_tlast=False))
  testbench.add_config(name="ASyncTlastWait40",generics=dict(g_data_length=40,g_use_async_fifo=True,g_prevent_fifo_writes_until_tlast=True))
  testbench.add_config(name="ASyncNoTlastWait40",generics=dict(g_data_length=40,g_use_async_fifo=True,g_prevent_fifo_writes_until_tlast=False))
  testbench.add_config(name="SyncTlastWait40",generics=dict(g_data_length=40,g_use_async_fifo=False,g_prevent_fifo_writes_until_tlast=True))
  testbench.add_config(name="SyncNoTlastWait40",generics=dict(g_data_length=40,g_use_async_fifo=False,g_prevent_fifo_writes_until_tlast=False))
  testbench.add_config(name="ASyncTlastWait96",generics=dict(g_data_length=96,g_use_async_fifo=True,g_prevent_fifo_writes_until_tlast=True))
  testbench.add_config(name="ASyncNoTlastWait96",generics=dict(g_data_length=96,g_use_async_fifo=True,g_prevent_fifo_writes_until_tlast=False))
  testbench.add_config(name="SyncTlastWait96",generics=dict(g_data_length=96,g_use_async_fifo=False,g_prevent_fifo_writes_until_tlast=True))
  testbench.add_config(name="SyncNoTlastWait96",generics=dict(g_data_length=96,g_use_async_fifo=False,g_prevent_fifo_writes_until_tlast=False))