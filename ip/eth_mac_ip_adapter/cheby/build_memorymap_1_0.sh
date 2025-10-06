#!/bin/sh
#Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
set -e
cheby --gen-hdl=../hdl/eth_mac_ip_adapter_cheby_1_0.vhd -i eth_mac_ip_adapter_1_0.cheby
cheby --doc=md --gen-doc=../docs/eth_mac_ip_adapter_cheby_1_0.adoc -i eth_mac_ip_adapter_1_0.cheby
cheby --consts-style=vhdl-ohwr --gen-consts -i eth_mac_ip_adapter_1_0.cheby > ../hdl/eth_mac_ip_adapter_cheby_consts_pkg_1_0.vhd