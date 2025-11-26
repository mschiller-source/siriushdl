#!/bin/sh
#Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA.
set -e
echo "Generating DBE Top"
cheby --gen-hdl=../hdl/dbe_proto_top_cheby_1_0.vhd -i dbe_proto_top_1_0.cheby
#cheby --doc=md --gen-doc=../docs/dbe_proto_top_cheby_1_0.adoc -i dbe_proto_top_1_0.cheby
cheby --consts-style=vhdl-ohwr --gen-consts -i dbe_proto_top_1_0.cheby > ../hdl/dbe_proto_top_cheby_consts_pkg_1_0.vhd
# Output Cheby constants to a single file to maintain usage in sirius_python cocotbs
cheby --consts-style=python --gen-consts -i dbe_proto_top_1_0.cheby > ../../../sirius_python/sirius_mmap/dbe_proto_top_consts.py
cheby --consts-style=python --gen-consts -i ../../jesd_ti_jmode30/cheby/jesd_ti_jmode30_1_0.cheby  >> ../../../sirius_python/sirius_mmap/dbe_proto_top_consts.py
cheby --consts-style=python --gen-consts -i ../../dbe_input_processor/cheby/dbe_input_processor_1_0.cheby  >> ../../../sirius_python/sirius_mmap/dbe_proto_top_consts.py
cheby --consts-style=python --gen-consts -i ../../aximm_reset/cheby/aximm_reset_1_0.cheby >> ../../../sirius_python/sirius_mmap/dbe_proto_top_consts.py
cheby --consts-style=python --gen-consts -i ../../dbe_input_processor/cheby/jesd_input_processor_with_aximm_1_0.cheby >> ../../../sirius_python/sirius_mmap/dbe_proto_top_consts.py
cheby --consts-style=python --gen-consts -i ../../math_casper_wb_fft_axi/cheby/math_casper_wb_fft_dbe_axi_1_0.cheby  >> ../../../sirius_python/sirius_mmap/dbe_proto_top_consts.py
cheby --consts-style=python --gen-consts -i ../../dsp_nci_spec_analyzer/cheby/dsp_nci_spec_analyzer_1_0.cheby   >> ../../../sirius_python/sirius_mmap/dbe_proto_top_consts.py
cheby --consts-style=python --gen-consts -i ../../aximm_fifo_fpga_to_sw/cheby/aximm_fifo_fpga_to_sw_cheby_1_0.cheby >> ../../../sirius_python/sirius_mmap/dbe_proto_top_consts.py
cheby --consts-style=python --gen-consts -i ../../aximm_fpga_version/cheby/aximm_fpga_version_1_0.cheby  >> ../../../sirius_python/sirius_mmap/dbe_proto_top_consts.py
cheby --consts-style=python --gen-consts -i ../../aximm_datacollector_ddr/cheby/aximm_datacollector_ddr_2_0.cheby  >> ../../../sirius_python/sirius_mmap/dbe_proto_top_consts.py
cheby --consts-style=python --gen-consts -i ../../axis_to_aximm/cheby/axis_to_aximm_1_0.cheby >> ../../../sirius_python/sirius_mmap/dbe_proto_top_consts.py
cheby --consts-style=python --gen-consts -i ../../clock_checker/cheby/clock_checker_1_0.cheby >> ../../../sirius_python/sirius_mmap/dbe_proto_top_consts.py
cheby --consts-style=python --gen-consts -i ../../dbe_subband_generator/cheby/dbe_subband_generator_1_0.cheby >> ../../../sirius_python/sirius_mmap/dbe_proto_top_consts.py
cheby --consts-style=python --gen-consts -i ../../dbe_subband_generator/cheby/dbe_subband_generator_config_ram_1_0.cheby >> ../../../sirius_python/sirius_mmap/dbe_proto_top_consts.py
cheby --consts-style=python --gen-consts -i ../../dbe_subband_generator/cheby/dbe_subband_lut_and_complex_mult_1_0.cheby >> ../../../sirius_python/sirius_mmap/dbe_proto_top_consts.py
cheby --consts-style=python --gen-consts -i ../../eth_ip_if/cheby/eth_ip_if_1_0.cheby >> ../../../sirius_python/sirius_mmap/dbe_proto_top_consts.py
cheby --consts-style=python --gen-consts -i ../../eth_ip_if/cheby/eth_mac_ip_regs.cheby >> ../../../sirius_python/sirius_mmap/dbe_proto_top_consts.py
cheby --consts-style=python --gen-consts -i ../../eth_ip_if/cheby/eth_xcvr_ip_regs.cheby >> ../../../sirius_python/sirius_mmap/dbe_proto_top_consts.py
cheby --consts-style=python --gen-consts -i ../../eth_mac_ip_adapter/cheby/eth_mac_ip_adapter_1_0.cheby >> ../../../sirius_python/sirius_mmap/dbe_proto_top_consts.py
cheby --consts-style=python --gen-consts -i ../../dbe_output_packetizer/cheby/dbe_output_packetizer_1_0.cheby >> ../../../sirius_python/sirius_mmap/dbe_proto_top_consts.py
cheby --consts-style=python --gen-consts -i ../../dbe_output_packetizer/cheby/dbe_output_packetizer_stream_config_1_0.cheby >> ../../../sirius_python/sirius_mmap/dbe_proto_top_consts.py
cheby --consts-style=python --gen-consts -i ../../dbe_switch/cheby/dbe_switch_1_0.cheby >> ../../../sirius_python/sirius_mmap/dbe_proto_top_consts.py
cheby --consts-style=python --gen-consts -i ../../dbe_switch/cheby/ingress_port_1_0.cheby >> ../../../sirius_python/sirius_mmap/dbe_proto_top_consts.py
cheby --consts-style=python --gen-consts -i ../../dbe_switch/cheby/egress_port_1_0.cheby >> ../../../sirius_python/sirius_mmap/dbe_proto_top_consts.py
cheby --consts-style=python --gen-consts -i ../../dbe_switch/cheby/lu_config_1_0.cheby >> ../../../sirius_python/sirius_mmap/dbe_proto_top_consts.py
cheby --consts-style=python --gen-consts -i ../../dbe_switch/cheby/eth_stats_1_0.cheby >> ../../../sirius_python/sirius_mmap/dbe_proto_top_consts.py

# Output Cheby constants to an indiviual files for usage in dbe_ip_utils.cores
cheby --consts-style=python --gen-consts -i ../../jesd_ti_jmode30/cheby/jesd_ti_jmode30_1_0.cheby  > ../../../sirius_python/sirius_mmap/jesd_ti_jmode30_consts.py
cheby --consts-style=python --gen-consts -i ../../dbe_input_processor/cheby/dbe_input_processor_1_0.cheby  > ../../../sirius_python/sirius_mmap/dbe_input_processor_consts.py
cheby --consts-style=python --gen-consts -i ../../aximm_reset/cheby/aximm_reset_1_0.cheby > ../../../sirius_python/sirius_mmap/aximm_reset_consts.py
cheby --consts-style=python --gen-consts -i ../../dbe_input_processor/cheby/jesd_input_processor_with_aximm_1_0.cheby > ../../../sirius_python/sirius_mmap/jesd_input_processor_with_aximm_consts.py
cheby --consts-style=python --gen-consts -i ../../math_casper_wb_fft_axi/cheby/math_casper_wb_fft_dbe_axi_1_0.cheby  > ../../../sirius_python/sirius_mmap/math_casper_wb_fft_dbe_axi_consts.py
cheby --consts-style=python --gen-consts -i ../../dsp_nci_spec_analyzer/cheby/dsp_nci_spec_analyzer_1_0.cheby   > ../../../sirius_python/sirius_mmap/dsp_nci_spec_analyzer_consts.py
cheby --consts-style=python --gen-consts -i ../../aximm_fifo_fpga_to_sw/cheby/aximm_fifo_fpga_to_sw_cheby_1_0.cheby > ../../../sirius_python/sirius_mmap/aximm_fifo_fpga_to_sw_consts.py
cheby --consts-style=python --gen-consts -i ../../aximm_fpga_version/cheby/aximm_fpga_version_1_0.cheby  > ../../../sirius_python/sirius_mmap/aximm_fpga_version_consts.py
cheby --consts-style=python --gen-consts -i ../../aximm_datacollector_ddr/cheby/aximm_datacollector_ddr_2_0.cheby  > ../../../sirius_python/sirius_mmap/aximm_datacollector_ddr_consts.py
cheby --consts-style=python --gen-consts -i ../../axis_to_aximm/cheby/axis_to_aximm_1_0.cheby > ../../../sirius_python/sirius_mmap/axis_to_aximm_consts.py
cheby --consts-style=python --gen-consts -i ../../clock_checker/cheby/clock_checker_1_0.cheby > ../../../sirius_python/sirius_mmap/clock_checker_consts.py
cheby --consts-style=python --gen-consts -i ../../dbe_subband_generator/cheby/dbe_subband_generator_1_0.cheby > ../../../sirius_python/sirius_mmap/dbe_subband_generator_consts.py
cheby --consts-style=python --gen-consts -i ../../dbe_subband_generator/cheby/dbe_subband_generator_config_ram_1_0.cheby >> ../../../sirius_python/sirius_mmap/dbe_subband_generator_consts.py
cheby --consts-style=python --gen-consts -i ../../dbe_subband_generator/cheby/dbe_subband_lut_and_complex_mult_1_0.cheby >> ../../../sirius_python/sirius_mmap/dbe_subband_generator_consts.py
cheby --consts-style=python --gen-consts -i ../../eth_ip_if/cheby/eth_mac_ip_regs.cheby > ../../../sirius_python/sirius_mmap/eth_mac_ip_regs_consts.py
cheby --consts-style=python --gen-consts -i ../../eth_ip_if/cheby/eth_xcvr_ip_regs.cheby > ../../../sirius_python/sirius_mmap/eth_xcvr_ip_regs_consts.py
cheby --consts-style=python --gen-consts -i ../../eth_mac_ip_adapter/cheby/eth_mac_ip_adapter_1_0.cheby > ../../../sirius_python/sirius_mmap/eth_mac_ip_adapter_consts.py
cheby --consts-style=python --gen-consts -i ../../dbe_output_packetizer/cheby/dbe_output_packetizer_1_0.cheby > ../../../sirius_python/sirius_mmap/dbe_output_packetizer_consts.py
cheby --consts-style=python --gen-consts -i ../../dbe_output_packetizer/cheby/dbe_output_packetizer_stream_config_1_0.cheby >> ../../../sirius_python/sirius_mmap/dbe_output_packetizer_consts.py
cheby --consts-style=python --gen-consts -i ../../dbe_switch/cheby/dbe_switch_1_0.cheby > ../../../sirius_python/sirius_mmap/dbe_switch_consts.py
cheby --consts-style=python --gen-consts -i ../../dbe_switch/cheby/ingress_port_1_0.cheby >> ../../../sirius_python/sirius_mmap/dbe_switch_consts.py
cheby --consts-style=python --gen-consts -i ../../dbe_switch/cheby/egress_port_1_0.cheby >> ../../../sirius_python/sirius_mmap/dbe_switch_consts.py
cheby --consts-style=python --gen-consts -i ../../dbe_switch/cheby/lu_config_1_0.cheby >> ../../../sirius_python/sirius_mmap/dbe_switch_consts.py
cheby --consts-style=python --gen-consts -i ../../dbe_switch/cheby/eth_stats_1_0.cheby >> ../../../sirius_python/sirius_mmap/dbe_switch_consts.py
