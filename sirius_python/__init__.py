#--------------------------------------------------------------------------------
#--
#-- Unit name:  Sirius Python Package
#-- Created by: Matthew Schiller
#-- Description: Package for SiriusHDL testbenches and fixed point models
#
#--------------------------------------------------------------------------------
#--Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
#-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
#--------------------------------------------------------------------------------
import os
import sys
# The cocotb testbenches read signals before the designs have driven them (e.g. tready before reset),
# and rely on U/X/Z reading as 0. VCST sets this only for cocotb 1.x; cocotb 2.1 and later need it too.
os.environ.setdefault("COCOTB_RESOLVE_X", "zeros")
from sirius_python.tb_dual_port_memory_1_0 import tb_dual_port_memory_1_0_setup
from sirius_python.tb_math_round_sat_1_0 import tb_math_round_sat_1_0_setup
from sirius_python.tb_dbe_input_processor_1_0 import tb_dbe_input_processor_1_0_setup
from sirius_python.tb_math_complex_mult_1_0 import tb_math_complex_mult_1_0_setup
from sirius_python.tb_axis_buffer_1_0 import tb_axis_buffer_1_0_setup
from sirius_python.tb_axis_width_adapter_1_0 import tb_axis_width_adapter_1_0_setup
from sirius_python.tb_aximm_fifo_fpga_to_sw_1_0 import tb_aximm_fifo_fpga_to_sw_1_0_setup
from sirius_python.tb_dsp_nci_spec_analyzer_1_0 import tb_dsp_nci_spec_analyzer_1_0_setup
#from sirius_python.tb_math_casper_wb_fft_axi_1_0 import tb_math_casper_wb_fft_axi_setup_1_0
from sirius_python.tb_dbe_proto_top_1_0 import tb_dbe_proto_top_setup_1_0
from sirius_python.quartus import add_quartus_ips
from sirius_python.tb_jesd_ti_jmode30_1_0 import tb_jesd_ti_jmode30_1_0
from sirius_python.tb_aximm_datacollector_ddr_1_0 import tb_aximm_datacollector_ddr_1_0
from sirius_python.tb_aximm_datacollector_ddr_2_0 import tb_aximm_datacollector_ddr_2_0
from sirius_python.tb_dbe_subband_generator_overlap_buffer_1_0 import tb_dbe_subband_generator_overlap_buffer_1_0
from sirius_python.tb_dbe_subband_generator_scheduler_1_0 import tb_dbe_subband_generator_scheduler_1_0
from sirius_python.tb_dbe_subband_generator_ifft_processor_1_0 import tb_dbe_subband_generator_ifft_processor_1_0
from sirius_python.tb_dbe_subband_generator_nco_1_0 import tb_dbe_subband_generator_nco_1_0
from sirius_python.tb_math_casper_wb_fft_dbe_axi_2_0 import tb_math_casper_wb_fft_dbe_axi_2_0
from sirius_python.tb_math_fft_engine_1_0 import tb_math_fft_engine_1_0
from sirius_python.tb_pseudo_random_gen_1_0 import tb_pseudo_random_gen_1_0_setup
from sirius_python.tb_math_mult_wide_1_0 import tb_math_mult_wide_1_0_setup
from sirius_python.compile_cern_general_cores import compile_cern_general_cores
from sirius_python.compile_verilog_axi import compile_verilog_axi
from sirius_python.compile_wb2axip import compile_wb2axip
from sirius_python.compile_siriushdl import compile_siriushdl
from sirius_python.tb_dbe_subband_generator_demo_1_0 import tb_dbe_subband_generator_demo_1_0
from sirius_python.sirius_mmap import * # pyright: ignore[reportWildcardImportFromLibrary]
from sirius_python.tb_seg_bus_bfm_1_0 import tb_seg_bus_bfm_1_0_setup
from sirius_python.tb_dbe_switch_1_0 import * # pyright: ignore[reportWildcardImportFromLibrary]
from sirius_python.tb_dbe_output_packetizer_1_0 import * # pyright: ignore[reportWildcardImportFromLibrary]