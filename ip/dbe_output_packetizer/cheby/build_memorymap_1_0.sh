#!/bin/sh
###############################################################################
# NRAO ngVLA
# SiriusHDL Library
###############################################################################
# Cheby file for Intel F-Tile IP
################################################################################
# Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
# Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
################################################################################
set -e
echo "Generating DBE Subband Processor"
cheby --gen-hdl=../hdl/dbe_output_packetizer_cheby_1_0.vhd -i dbe_output_packetizer_1_0.cheby
cheby --doc=md --gen-doc=../docs/dbe_output_packetizer_cheby_1_0.adoc -i dbe_output_packetizer_1_0.cheby
cheby --consts-style=vhdl-ohwr --gen-consts -i dbe_output_packetizer_1_0.cheby > ../hdl/dbe_output_packetizer_cheby_consts_pkg_1_0.vhd
cheby --consts-style=vhdl-ohwr --gen-consts -i dbe_output_packetizer_stream_config_1_0.cheby >> ../hdl/dbe_output_packetizer_cheby_consts_pkg_1_0.vhd