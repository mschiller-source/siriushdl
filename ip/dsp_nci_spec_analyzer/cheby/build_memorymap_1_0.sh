#!/bin/sh
set -e
cheby --gen-hdl=../hdl/dsp_nci_spec_analyzer_cheby_1_0.vhd -i dsp_nci_spec_analyzer_cheby_1_0.cheby
cheby --doc=md --gen-doc=../docs/dsp_nci_spec_analyzer_cheby_1_0.adoc -i dsp_nci_spec_analyzer_cheby_1_0.cheby
cheby --consts-style=vhdl-ohwr --gen-consts -i dsp_nci_spec_analyzer_cheby_1_0.cheby > ../hdl/dsp_nci_spec_analyzer_cheby_consts_pkg_1_0.vhd