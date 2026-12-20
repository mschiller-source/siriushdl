#!/usr/bin/env python3
#--------------------------------------------------------------------------------
#--
#-- Unit name:  compare_with_verilog.py
#-- Description: Runs the VHDL translations of the WB2AXIP and verilog-axi modules next to
#--              their Verilog originals and compares every output on every clock cycle
#
#--------------------------------------------------------------------------------
#--Copyright (C) 2026 Associated Universities, Inc. Washington DC, USA.
#-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
#--------------------------------------------------------------------------------
#
# This is the proof that the translations behave like the originals. It only works in a
# commit that still has the Verilog (external_ip/wb2axip and external_ip/verilog-axi) and the
# tb_*_compare_1_0.vhd testbenches, and it needs a simulator for both languages:
#
#   VUNIT_SIMULATOR=modelsim python scripts/compare_with_verilog.py --output-path <dir> [pattern]
#
# COMPARE_BLOCKS=skidbuffer,afifo,... limits the run to some of the blocks listed in BLOCKS.
# XBAR_VLOG_DIR / XBAR_VHDL_DIR point the crossbar comparison at changed copies of the sources,
# to check that the comparison notices a difference.
import itertools
import os
from os.path import abspath, dirname, join

from vunit import VUnit, VUnitCLI

ROOT = dirname(dirname(abspath(__file__)))
cli = VUnitCLI()
args = cli.parse_args()
vu = VUnit.from_args(args=args)
vu.add_vhdl_builtins()
vu.add_random()
vu.add_verification_components()

wb2axip = vu.add_library("wb2axip")
verilog_axi = vu.add_library("verilog_axi")
shdl = vu.add_library("siriushdl")
W = join(ROOT, "external_ip/wb2axip/rtl")
A = join(ROOT, "external_ip/verilog-axi/rtl")
_added = set()


def add_once(lib, path):
    if path not in _added:
        _added.add(path)
        lib.add_source_files(path)


def skidbuffer():
    add_once(wb2axip, join(W, "skidbuffer.v"))
    add_once(shdl, join(ROOT, "ip/skidbuffer/hdl/skidbuffer_1_0.vhd"))
    add_once(shdl, join(ROOT, "ip/skidbuffer/testbench/tb_skidbuffer_compare_1_0.vhd"))
    tb = shdl.test_bench("tb_skidbuffer_compare_1_0")
    for lp, outreg, pt, ini, dw in itertools.product((0, 1), (0, 1), (0, 1), (0, 1), (1, 8, 37)):
        tb.add_config(name=f"lp{lp}_outreg{outreg}_pt{pt}_init{ini}_dw{dw}",
                      generics=dict(g_opt_lowpower=lp, g_opt_outreg=outreg, g_opt_passthrough=pt,
                                    g_opt_initial=ini, g_dw=dw))


# (name, period of the first clock, period of the second clock, delay of the second clock), in ps
CLOCKS = [("eqphase", 10000, 10000, 3300), ("same", 10000, 10000, 0), ("near", 10000, 9970, 1234),
          ("fast2", 10000, 3170, 700), ("fast1", 3330, 10010, 450)]


def afifo():
    add_once(wb2axip, join(W, "wb2axip_afifo.v"))
    add_once(shdl, join(ROOT, "ip/aximm_cc/hdl/wb2axip_afifo_1_0.vhd"))
    add_once(shdl, join(ROOT, "ip/aximm_cc/testbench/tb_wb2axip_afifo_compare_1_0.vhd"))
    tb = shdl.test_bench("tb_wb2axip_afifo_compare_1_0")
    # (LGFIFO, WIDTH, NFF, WRITE_ON_POSEDGE, OPT_REGISTER_READS); the first is what axixclk uses
    # in aximm_cc, with the width of its widest word
    shapes = [(5, 71, 3, 1, 1), (5, 6, 3, 1, 1), (3, 16, 2, 1, 1), (2, 1, 2, 1, 1), (4, 9, 4, 1, 1),
              (3, 16, 2, 1, 0), (5, 33, 3, 1, 0), (3, 16, 2, 0, 1), (4, 8, 3, 0, 0), (7, 12, 5, 1, 1)]
    for (lg, width, nff, pos, reg), (cname, p1, p2, ph) in itertools.product(shapes, CLOCKS):
        tb.add_config(name=f"lg{lg}_w{width}_nff{nff}_pos{pos}_reg{reg}_{cname}",
                      generics=dict(g_lgfifo=lg, g_width=width, g_nff=nff, g_write_on_posedge=pos,
                                    g_opt_register_reads=reg, g_wclk_period_ps=p1,
                                    g_rclk_period_ps=p2, g_rclk_phase_ps=ph))


def axixclk():
    add_once(wb2axip, join(W, "wb2axip_afifo.v"))
    add_once(shdl, join(ROOT, "ip/aximm_cc/hdl/wb2axip_afifo_1_0.vhd"))
    add_once(wb2axip, join(W, "axixclk.v"))
    add_once(shdl, join(ROOT, "ip/aximm_cc/hdl/axixclk_1_0.vhd"))
    add_once(shdl, join(ROOT, "ip/aximm_cc/testbench/tb_axixclk_compare_1_0.vhd"))
    tb = shdl.test_bench("tb_axixclk_compare_1_0")
    cfgs = []
    # What aximm_cc uses: id 4, addr 32, data 32 or 64, XCLOCK_FFS 3, LGFIFO 5, each of the
    # read/write settings, on every pair of clocks
    for dw, (wo, ro), clk in itertools.product((32, 64), ((0, 0), (1, 0), (0, 1)), CLOCKS):
        cfgs.append((4, dw, 32, wo, ro, 3, 5, clk))
    cfgs.append((4, 32, 32, 1, 1, 3, 5, CLOCKS[0]))
    # Other shapes: (id, data, addr, write only, read only, XCLOCK_FFS, LGFIFO)
    others = [(1, 8, 1, 0, 0, 2, 2), (2, 128, 40, 0, 0, 2, 5), (4, 32, 32, 0, 0, 4, 3),
              (6, 16, 12, 0, 0, 3, 4), (3, 64, 20, 1, 0, 2, 3), (3, 64, 20, 0, 1, 5, 6)]
    for i, shape in enumerate(others):
        for clk in (CLOCKS[i % 5], CLOCKS[(i + 2) % 5], CLOCKS[(i + 3) % 5]):
            cfgs.append(shape + (clk,))
    for iw, dw, aw, wo, ro, ffs, lg, (cname, p1, p2, ph) in cfgs:
        tb.add_config(name=f"id{iw}_d{dw}_a{aw}_wo{wo}_ro{ro}_ffs{ffs}_lg{lg}_{cname}",
                      generics=dict(g_id_width=iw, g_data_width=dw, g_addr_width=aw, g_opt_write_only=wo,
                                    g_opt_read_only=ro, g_xclock_ffs=ffs, g_lgfifo=lg,
                                    g_s_clk_period_ps=p1, g_m_clk_period_ps=p2, g_m_clk_phase_ps=ph))


def sfifo():
    add_once(wb2axip, join(W, "wb2axip_sfifo.v"))
    add_once(shdl, join(ROOT, "ip/axis_to_aximm/hdl/wb2axip_sfifo_1_0.vhd"))
    add_once(shdl, join(ROOT, "ip/axis_to_aximm/testbench/tb_wb2axip_sfifo_compare_1_0.vhd"))
    tb = shdl.test_bench("tb_wb2axip_sfifo_compare_1_0")
    for asy, wof, roe in itertools.product((0, 1), (0, 1), (0, 1)):
        for bw, lg in ((8, 4), (1, 1), (37, 2), (516, 9)):
            tb.add_config(name=f"async{asy}_wof{wof}_roe{roe}_bw{bw}_lg{lg}",
                          generics=dict(g_opt_async_read=asy, g_opt_write_on_full=wof, g_opt_read_on_empty=roe,
                                        g_bw=bw, g_lgflen=lg, g_cycles=40000))


def axis2mm():
    add_once(wb2axip, join(W, "skidbuffer.v"))
    add_once(wb2axip, join(W, "wb2axip_sfifo.v"))
    add_once(wb2axip, join(W, "axis2mm.v"))
    add_once(shdl, join(ROOT, "ip/skidbuffer/hdl/skidbuffer_1_0.vhd"))
    add_once(shdl, join(ROOT, "ip/axis_to_aximm/hdl/wb2axip_sfifo_1_0.vhd"))
    add_once(shdl, join(ROOT, "ip/axis_to_aximm/hdl/axis2mm_1_0.vhd"))
    add_once(shdl, join(ROOT, "ip/axis_to_aximm/testbench/tb_axis2mm_compare_1_0.vhd"))
    tb = shdl.test_bench("tb_axis2mm_compare_1_0")
    # The settings of axis_to_aximm_1_0: skid buffer and register, TLAST sync, TREADY while idle,
    # key 0x26, FIFO of 512, registered FIFO read
    wrapper = dict(g_skidbuffer=1, g_skidregister=1, g_tlast_sync=1, g_tready_while_idle=1, g_abort_key=38,
                   g_lgfifo=9, g_lowpower=0, g_asyncmem=0)
    small = dict(wrapper, g_addr_width=32, g_data_width=32, g_id_width=2, g_tuser_width=0, g_lglen=24, g_axi_id=2)
    cycles = int(os.environ.get("AXIS2MM_CYCLES", "60000"))
    configs = {
        # as used in aximm_datacollector_ddr and in tb_axis_to_aximm_1_0
        "wrapper_ddr512": dict(wrapper, g_addr_width=33, g_data_width=512, g_id_width=4, g_tuser_width=1, g_lglen=33, g_axi_id=0),
        "wrapper_tb64": dict(wrapper, g_addr_width=33, g_data_width=64, g_id_width=8, g_tuser_width=4, g_lglen=33, g_axi_id=0),
        "wrapper_tb32": dict(wrapper, g_addr_width=24, g_data_width=32, g_id_width=4, g_tuser_width=4, g_lglen=16, g_axi_id=9),
        # each option flipped
        "small": small,
        "skidbuffer0": dict(small, g_skidbuffer=0, g_skidregister=0),
        "skidregister0": dict(small, g_skidregister=0),
        "tlast_sync0": dict(small, g_tlast_sync=0),
        "tready_while_idle0": dict(small, g_tready_while_idle=0),
        "lowpower1": dict(small, g_lowpower=1),
        "asyncmem1": dict(small, g_asyncmem=1),
        "all_flipped": dict(small, g_skidbuffer=0, g_skidregister=0, g_tlast_sync=0, g_tready_while_idle=0,
                            g_lowpower=1, g_asyncmem=1, g_tuser_width=5),
        # other sizes
        "fifo16_data16": dict(small, g_lgfifo=4, g_data_width=16, g_addr_width=20, g_lglen=20, g_id_width=1,
                              g_axi_id=1, g_abort_key=165),
        "fifo256_data128_wide": dict(small, g_lgfifo=8, g_data_width=128, g_addr_width=40, g_lglen=40,
                                     g_tuser_width=3, g_id_width=6, g_axi_id=45),
        "fifo1024_data1024": dict(small, g_lgfifo=10, g_data_width=1024, g_addr_width=32, g_lglen=30,
                                  g_asyncmem=1),
        "fifo4_minlen": dict(small, g_lgfifo=2, g_data_width=64, g_addr_width=16, g_lglen=11),
    }
    for name, gen in configs.items():
        tb.add_config(name=name, generics=dict(gen, g_cycles=cycles))


def axi_adapter():
    for f in ("axi_adapter_wr.v", "axi_adapter_rd.v", "axi_adapter.v"):
        add_once(verilog_axi, join(A, f))
    for f in ("axi_adapter_wr_1_0.vhd", "axi_adapter_rd_1_0.vhd", "axi_adapter_1_0.vhd"):
        add_once(shdl, join(ROOT, "ip/aximm_adapter/hdl", f))
    add_once(shdl, join(ROOT, "ip/aximm_adapter/testbench/tb_axi_adapter_compare_1_0.vhd"))
    tb = shdl.test_bench("tb_axi_adapter_compare_1_0")
    widths = ((32, 32), (64, 64), (32, 64), (32, 128), (64, 512), (64, 32), (128, 32), (512, 64))

    def cfg(s, m, tag="", **kw):
        g = dict(g_s_data_width=s, g_m_data_width=m)
        g.update(kw)
        tb.add_config(name=f"s{s}_m{m}{tag}", generics=g)

    for s, m in widths:
        cfg(s, m)                                              # the settings of aximm_adapter_1_0
        cfg(s, m, "_fwd0", g_forward_id=0)
        cfg(s, m, "_user", g_user_enable=1)
        if m > s:                                              # these two only matter when upsizing
            cfg(s, m, "_narrow", g_convert_narrow_burst=1)
            cfg(s, m, "_noconv", g_convert_burst=0)
    # everything away from the wrapper's settings at once, and odd address and ID widths
    cfg(32, 128, "_narrow_user_fwd0_a16", g_convert_narrow_burst=1, g_user_enable=1, g_forward_id=0, g_addr_width=16, g_id_width=1)
    cfg(128, 32, "_user_fwd0_a16", g_user_enable=1, g_forward_id=0, g_addr_width=16, g_id_width=1)
    cfg(32, 32, "_noconv_narrow", g_convert_burst=0, g_convert_narrow_burst=1)
    cfg(64, 512, "_a40_id12", g_addr_width=40, g_id_width=12)
    # the narrowest buses: one byte per word on one side
    cfg(8, 32, "_narrow", g_convert_narrow_burst=1)
    cfg(8, 16)
    cfg(32, 8)


def axixbar():
    if os.environ.get("XBAR_VLOG_DIR"):
        wdir = os.environ["XBAR_VLOG_DIR"]      # modified copies, for the checks of the options
    else:
        wdir = W
    hdir = os.environ.get("XBAR_VHDL_DIR", join(ROOT, "ip/aximm_cross_bar/hdl"))
    add_once(wb2axip, join(W, "skidbuffer.v"))
    add_once(wb2axip, join(wdir, "addrdecode.v"))
    add_once(wb2axip, join(wdir, "axixbar.v"))
    add_once(shdl, join(ROOT, "ip/skidbuffer/hdl/skidbuffer_1_0.vhd"))
    add_once(shdl, join(hdir, "addrdecode_1_0.vhd"))
    add_once(shdl, join(hdir, "axixbar_1_0.vhd"))
    add_once(shdl, join(ROOT, "ip/aximm_cross_bar/testbench/tb_addrdecode_compare_1_0.vhd"))
    add_once(shdl, join(ROOT, "ip/aximm_cross_bar/testbench/tb_axixbar_compare_1_0.vhd"))

    tb = shdl.test_bench("tb_addrdecode_compare_1_0")
    # ns, aw, dw, map, access
    shapes = [(1, 32, 8, 0, -1), (1, 32, 8, 1, -1), (1, 64, 21, 2, -1), (4, 32, 12, 0, -1), (4, 32, 12, 1, -1),
              (3, 16, 5, 0, -1), (5, 8, 1, 1, -1), (8, 32, 29, 0, -1), (16, 32, 12, 0, -1), (3, 64, 29, 2, -1),
              (4, 32, 12, 0, 0b1010), (4, 32, 12, 1, 0b1110), (4, 32, 12, 1, 0b0111), (1, 32, 8, 1, 0)]
    for (ns, aw, dw, mp, acc), reg, lp in itertools.product(shapes, (0, 1), (0, 1)):
        tb.add_config(name=f"ns{ns}_aw{aw}_dw{dw}_map{mp}_acc{acc}_reg{reg}_lp{lp}",
                      generics=dict(g_ns=ns, g_aw=aw, g_dw=dw, g_map=mp, g_access=acc, g_registered=reg,
                                    g_lowpower=lp))

    tb = shdl.test_bench("tb_axixbar_compare_1_0")
    # name: nm, ns, aw, dw, iw, linger, lgmaxburst, lowpower, qos, map
    cfgs = {
        "ddr_2x1":          (2, 1, 64, 512, 4, 8, 3, 0, 0, 2),   # as used in the library
        "ddr_2x1_lp":       (2, 1, 64, 512, 4, 8, 3, 1, 0, 2),
        "1x1":              (1, 1, 32, 32, 2, 4, 3, 0, 0, 0),
        "1x1_default":      (1, 1, 32, 32, 2, 4, 3, 0, 0, 1),
        "1x4":              (1, 4, 32, 32, 4, 4, 3, 0, 0, 0),
        "4x1":              (4, 1, 32, 64, 4, 8, 3, 0, 0, 0),
        "3x3":              (3, 3, 32, 32, 3, 4, 3, 0, 0, 0),
        "3x3_lp":           (3, 3, 32, 32, 3, 4, 3, 1, 0, 0),
        "3x3_qos":          (3, 3, 32, 32, 3, 4, 3, 0, 1, 0),
        "2x2_lp_qos":       (2, 2, 16, 8, 2, 3, 2, 1, 1, 0),
        "3x5_default_l0":   (3, 5, 32, 16, 5, 0, 2, 0, 0, 1),
        "5x3_l1":           (5, 3, 24, 32, 1, 1, 4, 0, 0, 0),
        "2x2_l2_mb5":       (2, 2, 32, 32, 4, 2, 5, 0, 0, 0),
        "2x4_l16":          (2, 4, 32, 64, 8, 16, 3, 0, 0, 0),
        "4x8":              (4, 8, 32, 32, 2, 4, 3, 0, 0, 0),    # the sizes the Verilog defaults to
        "4x4_default_lp_l0": (4, 4, 32, 32, 2, 0, 3, 1, 0, 1),
        "6x7_l5":           (6, 7, 40, 16, 6, 5, 3, 0, 0, 0),
        "2x3_ddrmap":       (2, 3, 64, 128, 4, 8, 3, 0, 0, 2),
    }
    only = os.environ.get("XBAR_CFGS")
    for name, (nm, ns, aw, dw, iw, linger, mb, lp, qos, mp) in cfgs.items():
        if only and name not in only.split(","):
            continue
        tb.add_config(name=name, generics=dict(g_nm=nm, g_ns=ns, g_aw=aw, g_dw=dw, g_iw=iw, g_linger=linger,
                                               g_lgmaxburst=mb, g_lowpower=lp, g_qos=qos, g_map=mp,
                                               g_cycles=int(os.environ.get("XBAR_CYCLES", "40000"))))


BLOCKS = {"skidbuffer": skidbuffer, "afifo": afifo, "axixclk": axixclk, "sfifo": sfifo, "axis2mm": axis2mm,
          "axi_adapter": axi_adapter, "axixbar": axixbar}
for name in os.environ.get("COMPARE_BLOCKS", ",".join(BLOCKS)).split(","):
    BLOCKS[name]()

# The component in a testbench is bound to the Verilog module in another library. +acc keeps
# the Verilog adapter visible when its two buses have the same width.
vu.set_sim_option("modelsim.vsim_flags", ["-L", "wb2axip", "-L", "verilog_axi", "-suppress", "14408",
                                          "-voptargs=+acc"])
vu.set_sim_option("disable_ieee_warnings", True)
vu.main()
