#!/bin/sh
set -e
cheby --gen-hdl=../hdl/aximm_fifo_fpga_to_sw_cheby_1_0.vhd -i aximm_fifo_fpga_to_sw_cheby_1_0.cheby
cheby --doc=md --gen-doc=../doc/aximm_fifo_fpga_to_sw_cheby_1_0.adoc -i aximm_fifo_fpga_to_sw_cheby_1_0.cheby
cheby --consts-style=vhdl-ohwr --gen-consts -i aximm_fifo_fpga_to_sw_cheby_1_0.cheby > ../hdl/aximm_fifo_fpga_to_sw_cheby_consts_pkg_1_0.vhd