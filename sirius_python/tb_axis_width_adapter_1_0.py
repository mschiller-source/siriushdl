#--------------------------------------------------------------------------------
#--
#-- Unit name:  tb_axis_width_adapter_1_0.py
#-- Created by: Matthew Schiller
#-- Description: Vunit Testbench for AXIS width adapter
#
#--------------------------------------------------------------------------------
#--Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
#-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
#--------------------------------------------------------------------------------
from vunit import VUnit
def tb_axis_width_adapter_1_0_setup(ui,vu):
  random_packets_to_generate = 250
  testbench=ui.test_bench("tb_axis_width_adapter_1_0")
  #testbench.set_attribute(".noquestafree","true")  # these tests for have issues in free questa, so only run them in other tools
  #testbench.set_attribute(".licquestaonly","true")
  testbench.add_config(name="480in_192out_medpcklength",generics=dict(g_input_width_tdata=480,g_output_width_tdata=192,g_random_packets_to_generate=random_packets_to_generate,g_min_packet_length=4,g_max_packet_length=1024))
  testbench.add_config(name="128in_16out_medpcklength",generics=dict(g_input_width_tdata=128,g_output_width_tdata=16,g_random_packets_to_generate=random_packets_to_generate,g_min_packet_length=4,g_max_packet_length=1024))
  testbench.add_config(name="32in_16out_medpcklength",generics=dict(g_input_width_tdata=32,g_output_width_tdata=16,g_random_packets_to_generate=random_packets_to_generate,g_min_packet_length=4,g_max_packet_length=1024))
  testbench.add_config(name="36in_32out_medpcklength",generics=dict(g_input_width_tdata=36,g_output_width_tdata=32,g_random_packets_to_generate=random_packets_to_generate,g_min_packet_length=4,g_max_packet_length=1024))
  testbench.add_config(name="36in_16out_medpcklength",generics=dict(g_input_width_tdata=36,g_output_width_tdata=16,g_random_packets_to_generate=random_packets_to_generate,g_min_packet_length=4,g_max_packet_length=1024))
  testbench.add_config(name="16in_16out_medpcklength",generics=dict(g_input_width_tdata=16,g_output_width_tdata=16,g_random_packets_to_generate=random_packets_to_generate,g_min_packet_length=4,g_max_packet_length=1024))
  testbench.add_config(name="16in_32out_medpcklength",generics=dict(g_input_width_tdata=16,g_output_width_tdata=32,g_random_packets_to_generate=random_packets_to_generate,g_min_packet_length=4,g_max_packet_length=1024))
  testbench.add_config(name="16in_128out_medpcklength",generics=dict(g_input_width_tdata=16,g_output_width_tdata=128,g_random_packets_to_generate=random_packets_to_generate,g_min_packet_length=4,g_max_packet_length=1024))
  testbench.add_config(name="16in_48out_medpcklength",generics=dict(g_input_width_tdata=16,g_output_width_tdata=48,g_random_packets_to_generate=random_packets_to_generate,g_min_packet_length=4,g_max_packet_length=1024))
  testbench.add_config(name="18in_36out_medpcklength",generics=dict(g_input_width_tdata=18,g_output_width_tdata=36,g_random_packets_to_generate=random_packets_to_generate,g_min_packet_length=4,g_max_packet_length=1024))
  testbench.add_config(name="18in_32out_medpcklength",generics=dict(g_input_width_tdata=18,g_output_width_tdata=32,g_random_packets_to_generate=random_packets_to_generate,g_min_packet_length=4,g_max_packet_length=1024))
  testbench.add_config(name="18in_24out_medpcklength",generics=dict(g_input_width_tdata=18,g_output_width_tdata=24,g_random_packets_to_generate=random_packets_to_generate,g_min_packet_length=4,g_max_packet_length=1024))
  testbench.add_config(name="36in_48out_medpcklength",generics=dict(g_input_width_tdata=36,g_output_width_tdata=48,g_random_packets_to_generate=random_packets_to_generate,g_min_packet_length=4,g_max_packet_length=1024))
  testbench.add_config(name="192in_512out_medpcklength",generics=dict(g_input_width_tdata=192,g_output_width_tdata=512,g_random_packets_to_generate=random_packets_to_generate,g_min_packet_length=4,g_max_packet_length=1024))
  testbench.add_config(name="288in_512out_medpcklength",generics=dict(g_input_width_tdata=288,g_output_width_tdata=512,g_random_packets_to_generate=random_packets_to_generate,g_min_packet_length=4,g_max_packet_length=1024))
  testbench.add_config(name="128in_16out_smallpcklength",generics=dict(g_input_width_tdata=128,g_output_width_tdata=16,g_random_packets_to_generate=100*random_packets_to_generate,g_min_packet_length=4,g_max_packet_length=12))
  testbench.add_config(name="32in_16out_smallpcklength",generics=dict(g_input_width_tdata=32,g_output_width_tdata=16,g_random_packets_to_generate=100*random_packets_to_generate,g_min_packet_length=4,g_max_packet_length=12))
  testbench.add_config(name="36in_32out_smallpcklength",generics=dict(g_input_width_tdata=36,g_output_width_tdata=32,g_random_packets_to_generate=100*random_packets_to_generate,g_min_packet_length=4,g_max_packet_length=12))
  testbench.add_config(name="36in_16out_smallpcklength",generics=dict(g_input_width_tdata=36,g_output_width_tdata=16,g_random_packets_to_generate=100*random_packets_to_generate,g_min_packet_length=4,g_max_packet_length=12))
  testbench.add_config(name="16in_16out_smallpcklength",generics=dict(g_input_width_tdata=16,g_output_width_tdata=16,g_random_packets_to_generate=100*random_packets_to_generate,g_min_packet_length=4,g_max_packet_length=12))
  testbench.add_config(name="16in_32out_smallpcklength",generics=dict(g_input_width_tdata=16,g_output_width_tdata=32,g_random_packets_to_generate=100*random_packets_to_generate,g_min_packet_length=4,g_max_packet_length=12))
  testbench.add_config(name="16in_128out_smallcklength",generics=dict(g_input_width_tdata=16,g_output_width_tdata=128,g_random_packets_to_generate=100*random_packets_to_generate,g_min_packet_length=4,g_max_packet_length=12))
  testbench.add_config(name="16in_48out_smallpcklength",generics=dict(g_input_width_tdata=16,g_output_width_tdata=48,g_random_packets_to_generate=100*random_packets_to_generate,g_min_packet_length=4,g_max_packet_length=12))
  testbench.add_config(name="18in_36out_smallpcklength",generics=dict(g_input_width_tdata=18,g_output_width_tdata=36,g_random_packets_to_generate=100*random_packets_to_generate,g_min_packet_length=4,g_max_packet_length=12))
  testbench.add_config(name="18in_32out_smallpcklength",generics=dict(g_input_width_tdata=18,g_output_width_tdata=32,g_random_packets_to_generate=100*random_packets_to_generate,g_min_packet_length=4,g_max_packet_length=12))
  testbench.add_config(name="18in_24out_smallpcklength",generics=dict(g_input_width_tdata=18,g_output_width_tdata=24,g_random_packets_to_generate=100*random_packets_to_generate,g_min_packet_length=4,g_max_packet_length=12))
  testbench.add_config(name="36in_48out_smallpcklength",generics=dict(g_input_width_tdata=36,g_output_width_tdata=48,g_random_packets_to_generate=100*random_packets_to_generate,g_min_packet_length=4,g_max_packet_length=12))
  testbench.add_config(name="192in_512out_smallpcklength",generics=dict(g_input_width_tdata=192,g_output_width_tdata=512,g_random_packets_to_generate=100*random_packets_to_generate,g_min_packet_length=4,g_max_packet_length=12))                       
  testbench.add_config(name="288in_512out_smallpcklength",generics=dict(g_input_width_tdata=288,g_output_width_tdata=512,g_random_packets_to_generate=100*random_packets_to_generate,g_min_packet_length=4,g_max_packet_length=12)) 