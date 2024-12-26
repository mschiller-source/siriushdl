#!/bin/sh
#Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
set -e
cheby --gen-hdl=../hdl/clock_checker_cheby_1_0.vhd -i clock_checker_1_0.cheby
cheby --doc=md --gen-doc=../docs/clock_checker_cheby_1_0.adoc -i clock_checker_1_0.cheby
cheby --consts-style=vhdl-ohwr --gen-consts -i clock_checker_1_0.cheby > ../hdl/clock_checker_cheby_consts_pkg_1_0.vhd