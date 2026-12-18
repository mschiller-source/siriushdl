import os
import shutil
from os.path import join
from vunit.sim_if.factory import SIMULATOR_FACTORY
def compile_siriushdl(vu,script_dir,includeverilog,args):

  if includeverilog:
    sim_name=vu.get_simulator_name()
    print("Including Verilog sources, setting up altera_mf library for simulator:",sim_name)
    if sim_name=="modelsim":
      # The Questa editions that come with Quartus have the Intel libraries compiled next to bin/
      vsim = shutil.which("vsim")
      questa_root = os.path.dirname(os.path.dirname(vsim)) if vsim else "/tools/quartus/2025.3/questa_fe"
      vu.add_external_library("altera_mf", join(questa_root, "intel/verilog/altera_mf"))
    elif sim_name=="rivierapro":
      vu.add_external_library("altera_mf_ver","/tools/aldec/vendor_libs/2025.04/intel_25.1_verilog/altera_mf_ver")
    else:
      print("Warning: Verilog sources included, but no altera_mf library path specified for simulator:",sim_name)

  shdl = vu.add_library("siriushdl")
  shdl.add_source_files(join(script_dir,"ip/pkg_siriushdl/hdl/*.vhd"),allow_empty=True)
  shdl.add_source_files(join(script_dir,"ip/cc_pulse_sync/hdl/*.vhd"),allow_empty=True)
  shdl.add_source_files(join(script_dir,"ip/cc_bus_ack_sync/hdl/*.vhd"),allow_empty=True)
  shdl.add_source_files(join(script_dir,"ip/dual_port_memory/hdl/*.vhd"),allow_empty=True)
  shdl.add_source_files(join(script_dir,"ip/fifo_sync/hdl/*.vhd"),allow_empty=True)
  shdl.add_source_files(join(script_dir,"ip/fifo_async/hdl/*.vhd"),allow_empty=True)

  # Round Sat actually has a setup script
  shdl.add_source_files(join(script_dir,"ip/math_round_sat/hdl/*.vhd"),allow_empty=True)

  # Mult
  shdl.add_source_files(join(script_dir,"ip/math_mult/hdl/*.vhd"),allow_empty=True)

  shdl.add_source_files(join(script_dir,"ip/math_complex_mult/hdl/*.vhd"),allow_empty=True)

  shdl.add_source_files(join(script_dir,"ip/math_log10/hdl/*.vhd"),allow_empty=True)

  # Dual time Multiplex CMult
  shdl.add_source_files(join(script_dir,"ip/math_complex_mult_altiq_dual/hdl/*.vhd"),allow_empty=True)

  # AXImm_fpga_version
  shdl.add_source_files(join(script_dir,"ip/aximm_fpga_version/hdl/*.vhd"),allow_empty=True)


  # axi Start packet generator
  shdl.add_source_files(join(script_dir,"ip/axis_start_packet_generator/hdl/*.vhd"),allow_empty=True)

  # axi reset
  shdl.add_source_files(join(script_dir,"ip/aximm_reset/hdl/*.vhd"),allow_empty=True)

  # axi bypass
  shdl.add_source_files(join(script_dir,"ip/aximm_bypass/hdl/*.vhd"),allow_empty=True)

  # aximm CC
  if includeverilog:
    shdl.add_source_files(join(script_dir,"ip/aximm_cc/hdl/*.vhd"),allow_empty=True)
    shdl.add_source_files(join(script_dir,"ip/aximm_cross_bar/hdl/*.vhd"),allow_empty=True)
    shdl.add_source_files(join(script_dir,"ip/aximm_adapter/hdl/*.vhd"),allow_empty=True)


  # clock checker
  shdl.add_source_files(join(script_dir,"ip/clock_checker/hdl/*.vhd"),allow_empty=True)
  shdl.add_source_files(join(script_dir,"ip/axis_buffer/hdl/*.vhd"),allow_empty=True)

  # AXI width adapter
  shdl.add_source_files(join(script_dir,"ip/axis_width_adapter/hdl/*.vhd"),allow_empty=True)


  # Compile the AXIMM Fifo FPGA to SW block
  shdl.add_source_files(join(script_dir,"ip/aximm_fifo_fpga_to_sw/hdl/*.vhd"),allow_empty=True)
  # compile the dsp_nci_block
  shdl.add_source_files(join(script_dir,"ip/dsp_nci_spec_analyzer/hdl/*.vhd"),allow_empty=True)

  # compile the FFT block
  if includeverilog:
    shdl.add_source_files(join(script_dir,"ip/math_fft_wb/testbench/math_fft_quad_port_verilog_1_0.v"),allow_empty=True)
  else:
    # use the VHDL model for the quad port ram
    shdl.add_source_files(join(script_dir,"ip/math_fft_wb/testbench/math_fft_quad_port_verilog_1_0.vhd"),allow_empty=True)
    #amf=vu.add_library("altera_mf_sim")
    #amf.add_source_files(join(script_dir,"ip/math_fft_wb/testbench/altera_mf.v"),allow_empty=True)
    
    #shdl.add_source_files(join(script_dir,"ip/math_fft_wb/hdl/quad_port_ram.vhd"),allow_empty=True)
  shdl.add_source_files(join(script_dir,"ip/math_fft_wb/hdl/math_fft_quad_port_ram_1_0.vhd"),allow_empty=True)
  shdl.add_source_files(join(script_dir,"ip/math_fft_wb/hdl/math_fft_pkg_1_0.vhd"),allow_empty=True)
  shdl.add_source_files(join(script_dir,"ip/math_fft_wb/hdl/math_fft_butterfly_1_0.vhd"),allow_empty=True)
  shdl.add_source_files(join(script_dir,"ip/math_fft_wb/hdl/math_fft_twiddle_rom_1_0.vhd"),allow_empty=True)
  shdl.add_source_files(join(script_dir,"ip/math_fft_wb/hdl/math_fft_stage_1_0.vhd"),allow_empty=True)
  shdl.add_source_files(join(script_dir,"ip/math_fft_wb/hdl/math_fft_par_stage_1_0.vhd"),allow_empty=True)
  shdl.add_source_files(join(script_dir,"ip/math_fft_wb/hdl/math_fft_output_reorder_1_0.vhd"),allow_empty=True)
  shdl.add_source_files(join(script_dir,"ip/math_fft_wb/hdl/math_fft_pipe_1_0.vhd"),allow_empty=True)
  shdl.add_source_files(join(script_dir,"ip/math_fft_wb/hdl/math_fft_bitrevorder_1_0.vhd"),allow_empty=True)
  shdl.add_source_files(join(script_dir,"ip/math_fft_wb/hdl/math_fft_par_engine_1_0.vhd"),allow_empty=True)


  shdl.add_source_files(join(script_dir,"ip/dsp_nci_spec_analyzer/hdl/*.vhd"),allow_empty=True)
  
  shdl.add_source_files(join(script_dir,"ip/dbe_input_processor/hdl/*.vhd"),allow_empty=True)
  # Add the Jesd Blocks
  shdl.add_source_files(join(script_dir,"ip/jesd_ti_jmode30/hdl/jesd204c_descrambler64_1_0.vhd"),allow_empty=True)
  shdl.add_source_files(join(script_dir,"ip/jesd_ti_jmode30/hdl/jesd204c_crc12_1_0.vhd"),allow_empty=True)
  shdl.add_source_files(join(script_dir,"ip/jesd_ti_jmode30/hdl/*.vhd"),allow_empty=True)

  # Pseudo-random number generator
  shdl.add_source_files(join(script_dir,"ip/pseudo_random_gen/hdl/*.vhd"),allow_empty=True)

  # math_mult_add
  shdl.add_source_files(join(script_dir,"ip/math_mult_add/hdl/*.vhd"),allow_empty=True)

  # math_mult_wide
  shdl.add_source_files(join(script_dir,"ip/math_mult_wide/hdl/*.vhd"),allow_empty=True)

  # NCO
  shdl.add_source_files(join(script_dir,"ip/math_nco_with_cmult/hdl/*.vhd"),allow_empty=True)

  # Subband Generator
  shdl.add_source_files(join(script_dir,"ip/dbe_subband_generator/hdl/*.vhd"),allow_empty=True)
  shdl.add_source_files(join(script_dir,"ip/math_casper_wb_fft_axi/hdl/*.vhd"),allow_empty=True)

  # Compile the Reset_Sync block
  shdl.add_source_files(join(script_dir,"ip/reset_sync/hdl/*.vhd"),allow_empty=True)


  # compile axis_arb_mux
  shdl.add_source_files(join(script_dir,"ip/axis_arb_mux/hdl/*.vhd"),allow_empty=True)

  # DBE Output Packetizer
  shdl.add_source_files(join(script_dir,"ip/pkg_ethernet/hdl/*.vhd"),allow_empty=True)
  # Pure VHDL, so these are compiled (and tested) with every simulator
  shdl.add_source_files(join(script_dir,"ip/axis_broadcast/hdl/*.vhd"),allow_empty=True)
  shdl.add_source_files(join(script_dir,"ip/eth_mac_ip_adapter/hdl/*.vhd"),allow_empty=True)
  shdl.add_source_files(join(script_dir,"ip/eth_ip_if/hdl/*.vhd"),allow_empty=True)
  if includeverilog:
    # Ethernet Blocks needs to be compiled to allow the top level to be compiled
    #
    shdl.add_source_files(join(script_dir,"ip/axis_to_aximm/hdl/*.vhd"),allow_empty=True)
    shdl.add_source_files(join(script_dir,"ip/aximm_datacollector_ddr/hdl/*.vhd"),allow_empty=True)
    shdl.add_source_files(join(script_dir,"ip/dbe_switch/hdl/eth_stats/*.vhd"),allow_empty=True)
    shdl.add_source_files(join(script_dir,"ip/dbe_switch/hdl/packet_filter/*.vhd"),allow_empty=True)
    shdl.add_source_files(join(script_dir,"ip/dbe_switch/hdl/packet_buffer/*.vhd"),allow_empty=True)
    shdl.add_source_files(join(script_dir,"ip/dbe_switch/hdl/ingress_port/*.vhd"),allow_empty=True)
    shdl.add_source_files(join(script_dir,"ip/dbe_switch/hdl/egress_port/*.vhd"),allow_empty=True)
    shdl.add_source_files(join(script_dir,"ip/dbe_switch/hdl/*.vhd"),allow_empty=True)
    shdl.add_source_files(join(script_dir,"ip/dbe_output_packetizer/hdl/*.vhd"),allow_empty=True)
    shdl.add_source_files("./ip/dbe_proto_top/hdl/*.vhd",allow_empty=True)


  shdl.add_compile_option("ghdl.a_flags",["-frelaxed","-Wshared"])
  #shdl.add_compile_option("nvc.a_flags",["--relaxed"])

  return shdl
