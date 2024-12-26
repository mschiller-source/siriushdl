#!/bin/sh
#Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
set -e
echo "Generating JESD input process"
cheby --gen-hdl=../hdl/jesd_input_processor_with_aximm_cheby_1_0.vhd -i jesd_input_processor_with_aximm_1_0.cheby
cheby --doc=md --gen-doc=../docs/jesd_input_processor_with_aximm_cheby_1_0.adoc -i jesd_input_processor_with_aximm_1_0.cheby
cheby --consts-style=vhdl-ohwr --gen-consts -i jesd_input_processor_with_aximm_1_0.cheby > ../hdl/jesd_input_processor_with_aximm_cheby_consts_pkg_1_0.vhd
echo "Generating DBE Input Processor"
cheby --gen-hdl=../hdl/dbe_input_processor_cheby_1_0.vhd -i dbe_input_processor_1_0.cheby
cheby --doc=md --gen-doc=../docs/dbe_input_processor_cheby_1_0.adoc -i dbe_input_processor_1_0.cheby
cheby --consts-style=vhdl-ohwr --gen-consts -i dbe_input_processor_1_0.cheby > ../hdl/dbe_input_processor_cheby_consts_pkg_1_0.vhd