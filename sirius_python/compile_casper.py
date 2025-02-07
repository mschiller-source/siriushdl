from os.path import join
from vunit.sim_if.factory import SIMULATOR_FACTORY
def compile_casper(vu,script_dir,args):
  lib_altera_mf = vu.add_library("altera_mf")
  lib_altera_mf.add_source_file(join(script_dir, "external_ip/casper_dspdevel/intel/altera_mf/altera_mf_components.vhd"))
  altera_mf_source_file = lib_altera_mf.add_source_file(join(script_dir, "external_ip/casper_dspdevel/intel/altera_mf/altera_mf.vhd"))

  # Compile Casper Libs
  lib_xpm = vu.add_library("xpm")
  lib_xpm.add_source_files(join(script_dir, "external_ip/casper_dspdevel/xilinx/xpm_vhdl/src/xpm/xpm_VCOMP.vhd"))
  xpm_source_file_base = lib_xpm.add_source_file(join(script_dir, "external_ip/casper_dspdevel/xilinx/xpm_vhdl/src/xpm/xpm_memory/hdl/xpm_memory_base.vhd"))
  xpm_source_file_sdpram = lib_xpm.add_source_file(join(script_dir, "external_ip/casper_dspdevel/xilinx/xpm_vhdl/src/xpm/xpm_memory/hdl/xpm_memory_sdpram.vhd"))
  xpm_source_file_tdpram = lib_xpm.add_source_file(join(script_dir, "external_ip/casper_dspdevel/xilinx/xpm_vhdl/src/xpm/xpm_memory/hdl/xpm_memory_tdpram.vhd"))
  xpm_source_file_tdpram = lib_xpm.add_source_file(join(script_dir, "external_ip/casper_dspdevel/xilinx/xpm_vhdl/src/xpm/xpm_memory/hdl/xpm_memory_sprom.vhd"))
  xpm_source_file_tdpram = lib_xpm.add_source_file(join(script_dir, "external_ip/casper_dspdevel/xilinx/xpm_vhdl/src/xpm/xpm_memory/hdl/xpm_memory_dprom.vhd"))
  xpm_source_file_sdpram.add_dependency_on(xpm_source_file_base)
  xpm_source_file_tdpram.add_dependency_on(xpm_source_file_base)

  ip_xpm_mult_lib = vu.add_library("ip_xpm_mult_lib", allow_duplicate=True)
  ip_cmult_3dsp = ip_xpm_mult_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/ip_xpm/mult/ip_cmult_rtl_3dsp.vhd"))
  ip_cmult_4dsp = ip_xpm_mult_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/ip_xpm/mult/ip_cmult_rtl_4dsp.vhd"))

  ip_stratixiv_mult_lib = vu.add_library("ip_stratixiv_mult_lib", allow_duplicate=True)
  ip_stratixiv_complex_mult_rtl = ip_stratixiv_mult_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/ip_stratixiv/mult/ip_stratixiv_complex_mult_rtl.vhd"))
  ip_stratixiv_complex_mult = ip_stratixiv_mult_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/ip_stratixiv/mult/ip_stratixiv_complex_mult.vhd"))
  ip_stratixiv_complex_mult.add_dependency_on(altera_mf_source_file)

  # XPM RAM library
  ip_xpm_ram_lib = vu.add_library("ip_xpm_ram_lib")
  ip_xpm_file_cr_cw = ip_xpm_ram_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/ip_xpm/ram/ip_xpm_ram_cr_cw.vhd"))
  ip_xpm_file_cr_cw.add_dependency_on(xpm_source_file_sdpram)
  ip_xpm_file_crw_crw = ip_xpm_ram_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/ip_xpm/ram/ip_xpm_ram_crw_crw.vhd"))
  ip_xpm_file_crw_crw.add_dependency_on(xpm_source_file_tdpram)
  ip_xpm_file_crw_crw = ip_xpm_ram_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/ip_xpm/ram/ip_xpm_rom_r_r.vhd"))
  ip_xpm_file_crw_crw.add_dependency_on(xpm_source_file_tdpram)

  # STRATIXIV RAM Library
  ip_stratixiv_ram_lib = vu.add_library("ip_stratixiv_ram_lib")
  ip_stratix_file_cr_cw = ip_stratixiv_ram_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/ip_stratixiv/ram/ip_stratixiv_ram_cr_cw.vhd"))
  ip_stratix_file_crw_crw = ip_stratixiv_ram_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/ip_stratixiv/ram/ip_stratixiv_ram_crw_crw.vhd"))
  ip_stratix_file_cr_cw.add_dependency_on(altera_mf_source_file)
  ip_stratix_file_crw_crw.add_dependency_on(altera_mf_source_file)

  # COMMON COMPONENTS Library 
  common_components_lib = vu.add_library("common_components_lib")
  common_components_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/common_components/common_pipeline.vhd"))
  common_components_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/common_components/common_bit_delay.vhd"))
  common_components_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/common_components/common_pipeline_sl.vhd"))
  common_components_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/common_components/common_delay.vhd"))
  common_components_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/common_components/common_select_symbol.vhd"))
  common_components_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/common_components/common_components_pkg.vhd"))

  # COMMON PACKAGE Library
  common_pkg_lib = vu.add_library("common_pkg_lib")
  common_pkg_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/common_pkg/fixed_float_types_c.vhd"))
  if SIMULATOR_FACTORY.select_simulator().name == "ghdl" or SIMULATOR_FACTORY.select_simulator().name == "nvc": # type: ignore
      common_pkg_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/common_pkg/fixed_generic_pkg_2008redirect.vhdl"))
      common_pkg_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/common_pkg/float_generic_pkg_2008redirect.vhdl"))
      common_pkg_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/common_pkg/float_pkg_c_2008redirect.vhdl"))
      common_pkg_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/common_pkg/fixed_pkg_c_2008redirect.vhdl"))
  else:
      # use the "hacked" up VHDL93 version in other simulators 
      common_pkg_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/common_pkg/fixed_pkg_c.vhd"))
      common_pkg_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/common_pkg/float_pkg_c.vhd")) 
  common_pkg_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/common_pkg/common_pkg.vhd"))
  common_pkg_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/common_pkg/common_str_pkg.vhd"))
  common_pkg_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/common_pkg/tb_common_pkg.vhd"))
  common_pkg_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/common_pkg/common_lfsr_sequences_pkg.vhd"))

  # TECHNOLOGY Library
  technology_lib = vu.add_library("technology_lib")
  if args.xilinx:
      technology_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/technology/technology_select_pkg.vhd"))
  elif args.versal:
      technology_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/technology/technology_select_pkg_versal.vhd"))
  else:
      # default to agilex
      technology_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/technology/technology_select_pkg_agilex.vhd"))
      
  # COMMON COUNTER Library
  casper_counter_lib = vu.add_library("casper_counter_lib")
  casper_counter_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_counter/common_counter.vhd"))

  # CASPER ADDER Library
  casper_adder_lib = vu.add_library("casper_adder_lib")
  casper_adder_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/casper_adder/common_add_sub.vhd"))

  # CASPER MUlTIPLIER Library
  casper_multiplier_lib = vu.add_library("casper_multiplier_lib")
  casper_multiplier_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_multiplier/tech_mult_component.vhd"))
  tech_complex_mult = casper_multiplier_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_multiplier/tech_complex_mult.vhd"))
  casper_multiplier_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_multiplier/tech_agilex_versal_cmult.vhd"))
  casper_multiplier_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_multiplier/common_complex_mult.vhd"))
  tech_complex_mult.add_dependency_on(ip_cmult_3dsp)
  tech_complex_mult.add_dependency_on(ip_cmult_4dsp)
  tech_complex_mult.add_dependency_on(ip_stratixiv_complex_mult)
  tech_complex_mult.add_dependency_on(ip_stratixiv_complex_mult_rtl)

  # CASPER MULTIPLEXER Library
  casper_multiplexer_lib = vu.add_library("casper_multiplexer_lib")
  casper_multiplexer_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/casper_multiplexer/common_multiplexer.vhd"))
  casper_multiplexer_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/casper_multiplexer/common_zip.vhd"))
  casper_multiplexer_lib.add_source_files(join(script_dir, "external_ip/casper_dspdevel/casper_multiplexer/common_demultiplexer.vhd"))

  # CASPER REQUANTIZE Library
  casper_requantize_lib = vu.add_library("casper_requantize_lib")
  casper_requantize_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_requantize/common_round.vhd"))
  casper_requantize_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_requantize/common_resize.vhd"))
  casper_requantize_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_requantize/common_requantize.vhd"))
  casper_requantize_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_requantize/r_shift_requantize.vhd"))

  # CASPER RAM Library
  casper_ram_lib = vu.add_library("casper_ram_lib")
  casper_ram_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_ram/common_ram_pkg.vhd"))
  casper_ram_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_ram/tech_memory_component_pkg.vhd"))
  casper_ram_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_ram/tech_memory_ram_crw_crw.vhd"))
  casper_ram_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_ram/tech_memory_ram_cr_cw.vhd"))
  casper_ram_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_ram/tech_memory_rom_r.vhd"))
  casper_ram_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_ram/tech_memory_rom_r_r.vhd"))
  casper_ram_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_ram/common_ram_crw_crw.vhd"))
  casper_ram_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_ram/common_ram_rw_rw.vhd"))
  casper_ram_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_ram/common_rom_r_r.vhd"))
  casper_ram_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_ram/common_ram_r_w.vhd"))
  casper_ram_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_ram/common_paged_ram_r_w.vhd"))
  casper_ram_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_ram/common_paged_ram_rw_rw.vhd"))
  casper_ram_lib.add_source_file(join(script_dir, "external_ip/casper_dspdevel/casper_ram/common_paged_ram_crw_crw.vhd"))

  # CASPER MEM Library
  casper_mm_lib = vu.add_library("casper_mm_lib")
  casper_mm_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/casper_mm/tb_common_mem_pkg.vhd"))

  # CASPER SIM TOOLS Library
  casper_sim_tools_lib =vu.add_library("casper_sim_tools_lib")
  casper_sim_tools_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/casper_sim_tools/common_wideband_data_scope.vhd"))

  r2sdf_fft_lib = vu.add_library("r2sdf_fft_lib")
  r2sdf_fft_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/r2sdf_fft/rTwoBF.vhd"))
  r2sdf_fft_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/r2sdf_fft/rTwoBFStage.vhd"))
  r2sdf_fft_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/r2sdf_fft/rTwoOrder.vhd"))
  r2sdf_fft_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/r2sdf_fft/twiddlesPkg.vhd"))
  r2sdf_fft_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/r2sdf_fft/rTwoSDFPkg.vhd"))
  r2sdf_fft_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/r2sdf_fft/rTwoWeights.vhd"))
  r2sdf_fft_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/r2sdf_fft/rTwoWMul.vhd"))
  r2sdf_fft_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/r2sdf_fft/rTwoSDFStage.vhd"))
  r2sdf_fft_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/r2sdf_fft/rTwoSDF.vhd"))

  wb_fft_lib = vu.add_library("wb_fft_lib")
  wb_fft_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/casper_wb_fft/fft_sepa.vhd"))
  wb_fft_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/casper_wb_fft/fft_gnrcs_intrfcs_pkg.vhd"))
  wb_fft_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/casper_wb_fft/tb_fft_pkg.vhd"))
  wb_fft_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/casper_wb_fft/fft_reorder_sepa_pipe.vhd"))
  wb_fft_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/casper_wb_fft/fft_r2_pipe.vhd"))
  wb_fft_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/casper_wb_fft/fft_r2_bf_par.vhd"))
  wb_fft_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/casper_wb_fft/fft_r2_par.vhd"))
  wb_fft_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/casper_wb_fft/fft_sepa_wide.vhd"))
  wb_fft_lib.add_source_file(join(script_dir,"external_ip/casper_dspdevel/casper_wb_fft/fft_r2_wide.vhd"))
