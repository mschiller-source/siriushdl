#!/bin/sh
#Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
set -e
echo "Generating DBE Subband Processor"
cheby --gen-hdl=../hdl/dbe_subband_generator_cheby_1_0.vhd -i dbe_subband_generator_1_0.cheby
cheby --gen-hdl=../hdl/dbe_subband_lut_and_complex_mult_cheby_1_0.vhd -i dbe_subband_lut_and_complex_mult_1_0.cheby
cheby --doc=md --gen-doc=../docs/dbe_subband_generator_cheby_1_0.adoc -i dbe_subband_generator_1_0.cheby
cheby --consts-style=vhdl-ohwr --gen-consts -i dbe_subband_generator_1_0.cheby > ../hdl/dbe_subband_generator_cheby_consts_pkg_1_0.vhd
cheby --consts-style=vhdl-ohwr --gen-consts -i dbe_subband_generator_config_ram_1_0.cheby > ../hdl/dbe_subband_generator_config_ram_cheby_consts_pkg_1_0.vhd
cheby --consts-style=vhdl-ohwr --gen-consts -i dbe_subband_lut_and_complex_mult_1_0.cheby > ../hdl/dbe_subband_lut_and_complex_mult_cheby_consts_pkg_1_0.vhd
