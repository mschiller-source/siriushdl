from vunit import VUnit
def tb_dual_port_memory_1_0_setup(ui):
  testbench=ui.test_bench("tb_dual_port_memory_1_0")
  testbench.add_config(name="DualClock",generics=dict(g_dual_clock=True))
  testbench.add_config(name="SingleClock",generics=dict(g_dual_clock=False))
