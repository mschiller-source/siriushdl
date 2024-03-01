#!/bin/sh
set -e
cheby --gen-hdl=../hdl/aximm_reset_cheby_1_0.vhd -i aximm_reset_1_0.cheby
cheby --doc=md --gen-doc=../docs/aximm_reset_cheby_1_0.adoc -i aximm_reset_1_0.cheby
cheby --consts-style=vhdl-ohwr --gen-consts -i aximm_reset_1_0.cheby > ../hdl/aximm_reset_cheby_consts_pkg_1_0.vhd