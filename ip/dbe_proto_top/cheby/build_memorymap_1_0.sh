#!/bin/sh
set -e
echo "Generating DBE Top"
cheby --gen-hdl=../hdl/dbe_proto_top_cheby_1_0.vhd -i dbe_proto_top_1_0.cheby
cheby --doc=md --gen-doc=../docs/dbe_proto_top_cheby_1_0.adoc -i dbe_proto_top_1_0.cheby
cheby --consts-style=vhdl-ohwr --gen-consts -i dbe_proto_top_1_0.cheby > ../hdl/dbe_proto_top_cheby_consts_pkg_1_0.vhd
