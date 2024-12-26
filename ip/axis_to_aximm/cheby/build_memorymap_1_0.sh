#!/bin/sh
#Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
set -e
echo "Generating AXIS_to_aximm"
#cheby --gen-hdl=../hdl/aximm_datacollector_cheby_1_0.vhd -i aximm_datacollector_ddr_1_0.cheby
cheby --doc=md --gen-doc=../docs/axis_to_aximm_1_0.adoc -i axis_to_aximm_1_0.cheby
cheby --consts-style=vhdl-ohwr --gen-consts -i axis_to_aximm_1_0.cheby > ../hdl/axis_to_aximm_consts_pkg_1_0.vhd
