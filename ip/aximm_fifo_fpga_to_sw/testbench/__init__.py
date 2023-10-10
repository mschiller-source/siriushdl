from vunit import VUnit
def tb_aximm_fifo_fpga_to_sw_1_0_setup(ui):
  testbench=ui.test_bench("tb_aximm_fifo_fpga_to_sw_1_0")
  testbench.add_config(name="ASyncTlastWait",generics=dict(g_use_async_fifo=True,g_prevent_fifo_writes_until_tlast=True))
  testbench.add_config(name="ASyncNoTlastWait",generics=dict(g_use_async_fifo=True,g_prevent_fifo_writes_until_tlast=False))
  testbench.add_config(name="SyncTlastWait",generics=dict(g_use_async_fifo=False,g_prevent_fifo_writes_until_tlast=True))
  testbench.add_config(name="SyncNoTlastWait",generics=dict(g_use_async_fifo=False,g_prevent_fifo_writes_until_tlast=False))
