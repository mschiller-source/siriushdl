from vunit import VUnit
def tb_jesd_input_processor_1_0_setup(ui):
  testbench=ui.test_bench("tb_jesd_input_processor_1_0")
  testbench.set_attribute(".noghdl","true")  # these tests for somereason crash ghdl, so we'll set up to skip in ghdl, at least during CI
  testbench.add_config(name="ppslength0",generics=dict(g_pps_length_sel=0))
  testbench.add_config(name="ppslength1",generics=dict(g_pps_length_sel=1))
  testbench.add_config(name="ppslength2",generics=dict(g_pps_length_sel=2))
  testbench.add_config(name="ppslength3",generics=dict(g_pps_length_sel=3))
  testbench.add_config(name="ppslength4",generics=dict(g_pps_length_sel=4))