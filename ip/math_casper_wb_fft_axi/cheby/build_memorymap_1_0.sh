#!/bin/sh
#Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA.
set -e
echo "Generating math_casper_wb_fft_dbe_axi"
cheby --gen-hdl=../hdl/math_casper_wb_fft_dbe_axi_cheby_1_0.vhd -i math_casper_wb_fft_dbe_axi_1_0.cheby
cheby --doc=md --gen-doc=../docs/math_casper_wb_fft_dbe_axi_cheby_1_0.adoc -i math_casper_wb_fft_dbe_axi_1_0.cheby
cheby --consts-style=vhdl-ohwr --gen-consts -i math_casper_wb_fft_dbe_axi_1_0.cheby > ../hdl/math_casper_wb_fft_dbe_axi_cheby_consts_pkg_1_0.vhd
