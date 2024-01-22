#!/bin/sh
set -e
cheby --gen-hdl=../hdl/jesd_input_processor_with_aximm_cheby_1_0.vhd -i jesd_input_processor_with_aximm_cheby_1_0.cheby
cheby --doc=md --gen-doc=../docs/jesd_input_processor_with_aximm_cheby_1_0.adoc -i jesd_input_processor_with_aximm_cheby_1_0.cheby
cheby --consts-style=vhdl-ohwr --gen-consts -i jesd_input_processor_with_aximm_cheby_1_0.cheby > ../hdl/jesd_input_processor_with_aximm_cheby_consts_pkg_1_0.vhd