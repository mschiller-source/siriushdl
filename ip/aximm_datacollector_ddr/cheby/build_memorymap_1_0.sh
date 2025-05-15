#!/bin/sh
#Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
set -e
echo "Generating AXIMM datacollector DDR"
cheby --gen-hdl=../hdl/aximm_datacollector_cheby_1_0.vhd -i aximm_datacollector_ddr_1_0.cheby
cheby --doc=md --gen-doc=../docs/aximm_datacollector_1_0.adoc -i aximm_datacollector_ddr_1_0.cheby
cheby --consts-style=vhdl-ohwr --gen-consts -i aximm_datacollector_ddr_1_0.cheby > ../hdl/aximm_datacollector_consts_pkg_1_0.vhd

cheby --gen-hdl=../hdl/aximm_datacollector_cheby_2_0.vhd -i aximm_datacollector_ddr_2_0.cheby
cheby --doc=md --gen-doc=../docs/aximm_datacollector_2_0.adoc -i aximm_datacollector_ddr_2_0.cheby
cheby --consts-style=vhdl-ohwr --gen-consts -i aximm_datacollector_ddr_2_0.cheby > ../hdl/aximm_datacollector_consts_pkg_2_0.vhd