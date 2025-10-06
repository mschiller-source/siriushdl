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
echo "Generating DBE Switch"
cheby --gen-hdl=../hdl/dbe_switch_cheby_1_0.vhd -i dbe_switch_1_0.cheby
cheby --gen-hdl=../hdl/ingress_port/ingress_port_cheby_1_0.vhd -i ingress_port_1_0.cheby
cheby --gen-hdl=../hdl/egress_port/egress_port_cheby_1_0.vhd -i egress_port_1_0.cheby
cheby --gen-hdl=../hdl/eth_stats/eth_stats_cheby_1_0.vhd -i eth_stats_1_0.cheby
cheby --consts-style=vhdl-ohwr --gen-consts -i dbe_switch_1_0.cheby > ../hdl/dbe_switch_cheby_consts_pkg_1_0.vhd
cheby --consts-style=vhdl-ohwr --gen-consts -i ingress_port_1_0.cheby >> ../hdl/dbe_switch_cheby_consts_pkg_1_0.vhd
cheby --consts-style=vhdl-ohwr --gen-consts -i lu_config_1_0.cheby >> ../hdl/dbe_switch_cheby_consts_pkg_1_0.vhd
cheby --consts-style=vhdl-ohwr --gen-consts -i egress_port_1_0.cheby >> ../hdl/dbe_switch_cheby_consts_pkg_1_0.vhd
cheby --consts-style=vhdl-ohwr --gen-consts -i eth_stats_1_0.cheby >> ../hdl/dbe_switch_cheby_consts_pkg_1_0.vhd