# wb2axip in SiriusHDL

This folder is a copy of https://github.com/mschiller-nrao/wb2axip (a fork of
ZipCPU/wb2axip) at commit 05e5e19f701575fb59237147f20648b072ff8b49. It used to be a
Git submodule. The licence is in `doc/` (see also the header of each file).

Changes made here since that commit:

- `rtl/axis2mm.v`: the stream skid buffer is cleared by the real reset only, not between
  transfers. Before, stream data that arrived while the core was idle never reached the
  TLAST synchronisation, so a transfer could start in the middle of a packet.
  Covered by `tb_axis_to_aximm_1_0.transfer_starts_after_tlast`.

Only the files listed in `sirius_python/compile_wb2axip.py` are compiled.
