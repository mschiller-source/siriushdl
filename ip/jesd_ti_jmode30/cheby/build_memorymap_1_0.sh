#!/bin/sh
#Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA.
set -e
echo "Generating JESD TI Jmode 30"
cheby --gen-hdl=../hdl/jesd_ti_jmode30_cheby_1_0.vhd -i jesd_ti_jmode30_1_0.cheby
cheby --doc=md --gen-doc=../docs/jesd_ti_jmode30_cheby_1_0.adoc -i jesd_ti_jmode30_1_0.cheby
cheby --consts-style=vhdl-ohwr --gen-consts -i jesd_ti_jmode30_1_0.cheby > ../hdl/jesd_ti_jmode30_cheby_consts_pkg_1_0.vhd