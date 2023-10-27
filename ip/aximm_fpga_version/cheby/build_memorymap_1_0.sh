#!/bin/sh
set -e
cheby --gen-hdl=../hdl/aximm_fpga_version_cheby_1_0.vhd -i aximm_fpga_version_cheby_1_0.cheby
cheby --doc=md --gen-doc=../doc/aximm_fpga_version_cheby_1_0.adoc -i aximm_fpga_version_cheby_1_0.cheby
cheby --consts-style=vhdl-ohwr --gen-consts -i aximm_fpga_version_cheby_1_0.cheby > ../hdl/aximm_fpga_version_cheby_consts_pkg_1_0.vhd