from vunit import VUnit
def tb_axis_width_adapter_1_0_setup(ui,vu):
  random_packets_to_generate = 250
  testbench=ui.test_bench("tb_axis_width_adapter_1_0")
  testbench.add_config(name="16in_16out_medpcklength",generics=dict(g_input_width_tdata=16,g_output_width_tdata=16,g_random_packets_to_generate=random_packets_to_generate,g_min_packet_length=1,g_max_packet_length=1024))
  testbench.add_config(name="16in_32out_medpcklength",generics=dict(g_input_width_tdata=16,g_output_width_tdata=32,g_random_packets_to_generate=random_packets_to_generate,g_min_packet_length=1,g_max_packet_length=1024))
  testbench.add_config(name="16in_128out_medpcklength",generics=dict(g_input_width_tdata=16,g_output_width_tdata=128,g_random_packets_to_generate=random_packets_to_generate,g_min_packet_length=1,g_max_packet_length=1024))
  testbench.add_config(name="16in_48out_medpcklength",generics=dict(g_input_width_tdata=16,g_output_width_tdata=48,g_random_packets_to_generate=random_packets_to_generate,g_min_packet_length=1,g_max_packet_length=1024))
  testbench.add_config(name="18in_36out_medpcklength",generics=dict(g_input_width_tdata=18,g_output_width_tdata=36,g_random_packets_to_generate=random_packets_to_generate,g_min_packet_length=1,g_max_packet_length=1024))
  testbench.add_config(name="18in_32out_medpcklength",generics=dict(g_input_width_tdata=18,g_output_width_tdata=32,g_random_packets_to_generate=random_packets_to_generate,g_min_packet_length=1,g_max_packet_length=1024))
  testbench.add_config(name="18in_24out_medpcklength",generics=dict(g_input_width_tdata=18,g_output_width_tdata=24,g_random_packets_to_generate=random_packets_to_generate,g_min_packet_length=1,g_max_packet_length=1024))
  testbench.add_config(name="36in_48out_medpcklength",generics=dict(g_input_width_tdata=36,g_output_width_tdata=48,g_random_packets_to_generate=random_packets_to_generate,g_min_packet_length=1,g_max_packet_length=1024))
  testbench.add_config(name="16in_16out_smallpcklength",generics=dict(g_input_width_tdata=16,g_output_width_tdata=16,g_random_packets_to_generate=100*random_packets_to_generate,g_min_packet_length=1,g_max_packet_length=8))
  testbench.add_config(name="16in_32out_smallpcklength",generics=dict(g_input_width_tdata=16,g_output_width_tdata=32,g_random_packets_to_generate=100*random_packets_to_generate,g_min_packet_length=1,g_max_packet_length=8))
  testbench.add_config(name="16in_128out_smallcklength",generics=dict(g_input_width_tdata=16,g_output_width_tdata=128,g_random_packets_to_generate=100*random_packets_to_generate,g_min_packet_length=1,g_max_packet_length=8))
  testbench.add_config(name="16in_48out_smallpcklength",generics=dict(g_input_width_tdata=16,g_output_width_tdata=48,g_random_packets_to_generate=100*random_packets_to_generate,g_min_packet_length=1,g_max_packet_length=8))
  testbench.add_config(name="18in_36out_smallpcklength",generics=dict(g_input_width_tdata=18,g_output_width_tdata=36,g_random_packets_to_generate=100*random_packets_to_generate,g_min_packet_length=1,g_max_packet_length=8))
  testbench.add_config(name="18in_32out_smallpcklength",generics=dict(g_input_width_tdata=18,g_output_width_tdata=32,g_random_packets_to_generate=100*random_packets_to_generate,g_min_packet_length=1,g_max_packet_length=8))
  testbench.add_config(name="18in_24out_smallpcklength",generics=dict(g_input_width_tdata=18,g_output_width_tdata=24,g_random_packets_to_generate=100*random_packets_to_generate,g_min_packet_length=1,g_max_packet_length=8))
  testbench.add_config(name="36in_48out_smallpcklength",generics=dict(g_input_width_tdata=36,g_output_width_tdata=48,g_random_packets_to_generate=100*random_packets_to_generate,g_min_packet_length=1,g_max_packet_length=8))
                       
