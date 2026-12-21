# Licences of code that SiriusHDL took from other projects

SiriusHDL itself is under the 3-Clause BSD License (`LICENSE` in the top folder). The files below are VHDL translations of Verilog from two other projects and stay under the licence of their original. Each file names its original, the original's copyright holder and the licence in its header.

## WB2AXIP — Apache License 2.0

Original: https://github.com/ZipCPU/wb2axip, Copyright (C) Gisselquist Technology, LLC. Translated from the fork https://github.com/mschiller-nrao/wb2axip at commit 05e5e19f701575fb59237147f20648b072ff8b49. Licence text: `Apache-2.0.txt`.

| SiriusHDL file | Original |
| --- | --- |
| `ip/skidbuffer/hdl/skidbuffer_1_0.vhd` | `rtl/skidbuffer.v` |
| `ip/aximm_cc/hdl/wb2axip_afifo_1_0.vhd` | `rtl/wb2axip_afifo.v` (`afifo.v`) |
| `ip/aximm_cc/hdl/axixclk_1_0.vhd` | `rtl/axixclk.v` |
| `ip/axis_to_aximm/hdl/wb2axip_sfifo_1_0.vhd` | `rtl/wb2axip_sfifo.v` (`sfifo.v`), which its author granted to the public domain |
| `ip/axis_to_aximm/hdl/axis2mm_1_0.vhd` | `rtl/axis2mm.v` |
| `ip/aximm_cross_bar/hdl/addrdecode_1_0.vhd` | `rtl/addrdecode.v` |
| `ip/aximm_cross_bar/hdl/axixbar_1_0.vhd` | `rtl/axixbar.v` |

Changes from the originals:

- The language: every file is a translation to VHDL-2008, without the formal properties of the original.
- `axis2mm_1_0.vhd`: the stream skid buffer is cleared by the reset only, not between transfers. Before, stream data that arrived while the core was idle never reached the TLAST synchronisation, so a transfer could start in the middle of a packet. (SiriusHDL had made this change in its copy of the Verilog before the translation.)
- `axis2mm_1_0.vhd` does not support `OPT_CLKGATE = 1`.
- `axixbar_1_0.vhd`: a write to an address of no slave waits until all data of such a write before it has come in. The original answers the first of the two with the ID of the second. This was changed after the comparison described below.
- `axixbar_1_0.vhd` and `addrdecode_1_0.vhd`: `SLAVE_ADDR`, `SLAVE_MASK` have no default value, and `ACCESS_ALLOWED` is an unconstrained vector.

## verilog-axi — MIT License

Original: https://github.com/alexforencich/verilog-axi, Copyright (c) 2018 Alex Forencich. Translated from commit 38915fb. Licence text: `verilog-axi-MIT.txt`.

| SiriusHDL file | Original |
| --- | --- |
| `ip/aximm_adapter/hdl/axi_adapter_1_0.vhd` | `rtl/axi_adapter.v` |
| `ip/aximm_adapter/hdl/axi_adapter_wr_1_0.vhd` | `rtl/axi_adapter_wr.v` |
| `ip/aximm_adapter/hdl/axi_adapter_rd_1_0.vhd` | `rtl/axi_adapter_rd.v` |

## How the translations were checked

Each translation ran next to its Verilog original with the same inputs, and every output was compared on every clock cycle, with random and directed input: 1,000 tests in all. The testbenches (`tb_*_compare_1_0.vhd`) and the script that runs them (`scripts/compare_with_verilog.py`) are in the Git history, in the commit before the Verilog was removed. They need a simulator for both languages.
