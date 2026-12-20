#--------------------------------------------------------------------------------
#--
#-- Unit name:  run.py
#-- Created by: Matthew Schiller
#-- Description: VUnit/VCST run script for every SiriusHDL testbench
#
#--------------------------------------------------------------------------------
#--Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA.
#-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
#--------------------------------------------------------------------------------
#
# One script for all testbenches, so that a single run can keep every processor core busy:
#
#   python run.py --num-threads $(nproc)             every VHDL-only testbench (what CI runs)
#   python run.py "*axis_buffer*"                    only the tests matching a pattern
#   python run.py --list                             list the tests
#   python run.py --long                             longer variants of some testbenches
#   python run.py --eth                              also the Ethernet testbenches
#
# The simulator is chosen with the VUNIT_SIMULATOR environment variable (nvc, ghdl, modelsim, ...).
import os
import resource
import signal
import sys
import threading
import time
from os.path import join, abspath, split
from pathlib import Path
from vcst import VCST
from vunit import VUnitCLI

script_dir, _ = split(abspath(__file__))
sys.path.append(script_dir)
sys.path.append(join(script_dir, "sirius_python"))
import sirius_python as sp

# GHDL keeps the signals of a design on the stack, and the usual 8 MB limit is too small for
# tb_axis_to_aximm: its simulation ends with a segmentation fault before the first time step.
# Simulators started from here inherit this limit.
_STACK_BYTES = 256 * 1024 * 1024
_soft, _hard = resource.getrlimit(resource.RLIMIT_STACK)
if _soft != resource.RLIM_INFINITY and _soft < _STACK_BYTES:
    _want = _STACK_BYTES if _hard == resource.RLIM_INFINITY else min(_STACK_BYTES, _hard)
    resource.setrlimit(resource.RLIMIT_STACK, (_want, _hard))

root = Path(script_dir)

###############################
# Command line
###############################
cli = VUnitCLI()
cli.parser.add_argument('--long', action='store_true', help='Run the long Tests')
cli.parser.add_argument('--versal', action='store_true', help='Run with Versal DSP components')
cli.parser.add_argument('--xilinx', action='store_true', help='Run with xilinx (pre-versal) DSP components')
cli.parser.add_argument('--eth', action='store_true',
                        help='Also run the Ethernet switch and packetizer testbenches')
cli.parser.add_argument('--known-failures', action='store_true',
                        help='Also run the tests that show a known, open problem of a design')
args = cli.parse_args()
# Tests with the attribute .known_failure fail until the design is fixed, see where it is set
if not args.known_failures:
  args.without_attributes = (args.without_attributes or []) + [".known_failure"]
# Tests with the attribute .long_only take hours and only run with --long
if not args.long:
  args.without_attributes = (args.without_attributes or []) + [".long_only"]

# The FFT testbenches write their twiddle tables to this directory and the Python models read them
# from it (see twiddle_file_dir in sirius_python/math_fft_engine_1_0.py)
os.environ["SIRIUS_TWIDDLE_DIR"] = join(abspath(args.output_path), "twiddle_tables")
os.makedirs(os.environ["SIRIUS_TWIDDLE_DIR"], exist_ok=True)
# cocotb tests run inside the simulator and cannot see the options; this tells them about --long
os.environ["SIRIUS_LONG_TESTS"] = "1" if args.long else "0"

vu = VCST.from_args(args=args)
vu.add_vhdl_builtins()
vu.add_random()
vu.add_verification_components()

###############################
# Libraries
###############################
cgc = sp.compile_cern_general_cores(vu, script_dir, args)
# Siriushdl without testbenches
shdl = sp.compile_siriushdl(vu, script_dir, args)


def add_tb(pattern):
  shdl.add_source_files(join(script_dir, pattern), allow_empty=True)


# An attribute lets a run pick out a group of testbenches (see the CI jobs):
#   --with-attributes .long        the testbenches that --long makes longer

###############################
# VUnit testbenches
###############################
# Basic building blocks
add_tb("ip/pkg_siriushdl/testbench/*.vhd")
add_tb("ip/reset_sync/testbench/*.vhd")
add_tb("ip/cc_pulse_sync/testbench/*.vhd")
add_tb("ip/cc_bus_ack_sync/testbench/*.vhd")
add_tb("ip/dual_port_memory/testbench/*.vhd")
sp.tb_dual_port_memory_1_0_setup(shdl)
add_tb("ip/fifo_sync/testbench/*.vhd")
add_tb("ip/fifo_async/testbench/*.vhd")
add_tb("ip/math_round_sat/testbench/*.vhd")
sp.tb_math_round_sat_1_0_setup(shdl)
add_tb("ip/math_mult/testbench/*.vhd")
add_tb("ip/math_complex_mult/testbench/*.vhd")
sp.tb_math_complex_mult_1_0_setup(shdl)
add_tb("ip/math_log10/testbench/*.vhd")
add_tb("ip/math_complex_mult_altiq_dual/testbench/*.vhd")
add_tb("ip/math_mult_wide/testbench/tb_math_mult_wide_1_0.vhd")
sp.tb_math_mult_wide_1_0_setup(shdl)
add_tb("ip/pseudo_random_gen/testbench/*.vhd")
sp.tb_pseudo_random_gen_1_0_setup(shdl)
add_tb("ip/math_mult_add/testbench/*.vhd")
add_tb("ip/math_nco_with_cmult/testbench/*.vhd")
add_tb("ip/clock_checker/testbench/*.vhd")

# AXI memory mapped and AXI stream blocks
add_tb("ip/aximm_fpga_version/testbench/*.vhd")
add_tb("ip/aximm_reset/testbench/*.vhd")
add_tb("ip/aximm_bypass/testbench/*.vhd")
add_tb("ip/aximm_fifo_fpga_to_sw/testbench/*.vhd")
sp.tb_aximm_fifo_fpga_to_sw_1_0_setup(shdl)
add_tb("ip/axis_start_packet_generator/testbench/*.vhd")
add_tb("ip/axis_arb_mux/testbench/*.vhd")
add_tb("ip/axis_broadcast/testbench/*.vhd")
add_tb("ip/eth_ip_if/testbench/*.vhd")
add_tb("ip/axis_buffer/testbench/*.vhd")
sp.tb_axis_buffer_1_0_setup(shdl, vu, 0 if args.long else 1)
shdl.test_bench("tb_axis_buffer_1_0").set_attribute(".long", "true")
add_tb("ip/axis_width_adapter/testbench/*.vhd")
sp.tb_axis_width_adapter_1_0_setup(shdl, vu)

# Signal processing
add_tb("ip/dsp_nci_spec_analyzer/testbench/*.vhd")
sp.tb_dsp_nci_spec_analyzer_1_0_setup(shdl, 0 if args.long else 1)
shdl.test_bench("tb_dsp_nci_spec_analyzer_1_0").set_attribute(".long", "true")

# JESD and the DBE input processor
add_tb("ip/jesd_ti_jmode30/testbench/*.vhd")
add_tb("ip/dbe_input_processor/testbench/pkg_dbe_input_processor_def.vhd")
add_tb("ip/dbe_input_processor/testbench/tb_dbe_input_processor_1_0.vhd")
sp.tb_dbe_input_processor_1_0_setup(shdl)

###############################
# cocotb testbenches
###############################
# Subband generator
add_tb("ip/dbe_subband_generator/testbench/*.vhd")
sp.tb_dbe_subband_generator_overlap_buffer_1_0(shdl, vu, root)
sp.tb_dbe_subband_generator_scheduler_1_0(shdl, vu, root)
sp.tb_dbe_subband_generator_ifft_processor_1_0(shdl, vu, root)
sp.tb_dbe_subband_generator_nco_1_0(shdl, vu, root)

# FFTs
add_tb("ip/math_casper_wb_fft_axi/testbench/*.vhd")
sp.tb_math_casper_wb_fft_dbe_axi_2_0(shdl, vu, root)
add_tb("ip/math_fft_wb/testbench/math_fft_engine_cocotb_1_0.vhd")
sp.tb_math_fft_engine_1_0(shdl, vu, root)

###############################
# AXI4 memory mapped blocks, the data collector and the top levels
###############################
add_tb("ip/aximm_adapter/testbench/*.vhd")
add_tb("ip/aximm_cc/testbench/*.vhd")
add_tb("ip/aximm_cross_bar/testbench/tb_aximm_cross_bar_1_0.vhd")
tb_xbar = shdl.test_bench("tb_aximm_cross_bar_1_0")
# The memory models of this testbench need more than NVC's 64 MB heap
tb_xbar.set_sim_option("nvc.heap_size", "512m")
# Two open problems of the crossbar, the same in the Verilog original of axixbar_1_0:
#  - two writes to addresses of no worker, one right after the other, get the wrong BID
#  - the write only and read only generics have no effect on a controller without clock crossing
for name in ["unmapped_writes_back_to_back_keep_their_ids",
             "datacollector_write_only_controller_takes_no_reads"]:
  tb_xbar.test(name).set_attribute(".known_failure", "true")
add_tb("ip/axis_to_aximm/testbench/*.vhd")
sp.tb_dbe_subband_generator_demo_1_0(shdl, vu, root)
# Hours of simulation in NVC and GHDL, so only with --long (and then 32 packets for a channel)
shdl.test_bench("dbe_subband_generator_demo_cocotb_1_0").set_attribute(".long", "true")
shdl.test_bench("dbe_subband_generator_demo_cocotb_1_0").set_attribute(".long_only", "true")
add_tb("ip/aximm_datacollector_ddr/testbench/*.vhd")
sp.tb_aximm_datacollector_ddr_1_0(shdl, vu, root)
sp.tb_aximm_datacollector_ddr_2_0(shdl, vu, root)
# Not in GHDL: it stops at time 0 with "bound check failure at axis_buffer_1_0.vhd:658", in the
# axis_buffer of dbe_iq_split (a vector length that NVC and Questa accept). An open problem.
for name in ["aximm_datacollector_ddr_cocotb_1_0", "aximm_datacollector_ddr_cocotb_2_0"]:
  shdl.test_bench(name).set_attribute(".noghdl", "true")
sp.tb_jesd_ti_jmode30_1_0(shdl, vu, root)
add_tb("ip/dbe_proto_top/testbench/dbe_proto_top_intel_demo_cocotb_1_0.vhd")
sp.tb_dbe_proto_top_setup_1_0(shdl, vu, root)
# This test has never run in CI (it was limited to the licensed Questa). It still expects
# Questa's start directory for the files it writes, and stops in the first nanosecond.
shdl.test_bench("dbe_proto_top_intel_demo_cocotb_1_0").set_attribute(".known_failure", "true")

if args.eth:
  add_tb("ip/pkg_ethernet/testbench/*.vhd")
  add_tb("ip/dbe_switch/testbench/tb_packet_filter_1_0.vhd")
  add_tb("ip/dbe_switch/testbench/dbe_switch_cocotb_1_0.vhd")
  add_tb("ip/dbe_output_packetizer/testbench/*.vhd")
  sp.tb_seg_bus_bfm_1_0_setup(shdl)
  sp.tb_packet_filter_1_0_setup(shdl)
  sp.tb_dbe_switch_1_0_setup(shdl, vu, root)
  sp.tb_dbe_output_packetizer_1_0_setup(shdl, vu, root)

###############################
# Simulator options
###############################
# The options for all testbenches come first: setting an option on the project or a library
# replaces what was set on the testbenches in it.
vu.set_compile_option("ghdl.a_flags", ["-frelaxed", "-fsynopsys", "-fexplicit", "-Wno-hide"])
vu.set_compile_option("nvc.a_flags", ["--relaxed"])
vu.set_sim_option("ghdl.sim_flags", ["--max-stack-alloc=8192"])
vu.set_sim_option("ghdl.elab_flags", ["-frelaxed", "-fsynopsys", "-fexplicit", "--syn-binding"])
shdl.set_sim_option("ghdl.elab_flags", ["-frelaxed", "-Wshared"])
shdl.set_sim_option("disable_ieee_warnings", 1)
# Questa: optimize each design once in a step of its own, before its simulations. Otherwise every
# simulation optimizes into the shared library, and tests running in parallel wait for each
# other's lock or hang (VUnit issue #899).
shdl.set_sim_option("modelsim.three_step_flow", True)
# Don't optimize in GUI mode
shdl.set_sim_option("modelsim.vsim_flags.gui", ["-voptargs=+acc", "-suppress 14408"])
shdl.set_sim_option("modelsim.vsim_flags", ["-suppress 14408"])

# Testbenches with needs of their own
# The input processor needs more memory than NVC gives a simulation by default
tb_input = shdl.test_bench("tb_dbe_input_processor_1_0")
tb_input.set_sim_option("nvc.heap_size", "512m")
tb_input.set_sim_option("nvc.global_flags", ["-M512m"])
# Questa options of the multiplier, random generator and NCO testbenches
for name in ("tb_math_mult_2_0", "tb_math_mult_wide_1_0", "tb_pseudo_random_gen_1_0",
             "dbe_subband_generator_nco_cocotb_1_0"):
  shdl.test_bench(name).set_sim_option(
      "modelsim.vsim_flags", ["-t 1ps", "+vhdlvariable", "-fatal 86", "-suppress 14408", "-voptargs=+acc"])

###############################
# Questa end-of-simulation guard
###############################
def end_stuck_questa(test_output, idle_seconds=120, period=30):
  """End Questa simulations that have finished their test but never return.

  Now and then Questa (seen with Altera Starter 2025.2) spins forever in the stop that ends a
  simulation, after the testbench has written test_suite_done to its results file. VUnit reads the
  verdict from that file, so ending the simulator loses nothing: the test is reported as usual.
  """
  while True:
    time.sleep(period)
    for proc in Path("/proc").glob("[0-9]*"):
      try:
        if (proc / "comm").read_text().strip() != "vsimk":
          continue
        # A simulator of a test logs to <output of the test>/modelsim/transcript
        words = (proc / "cmdline").read_bytes().decode(errors="replace").split("\0")
        transcript = Path(words[words.index("-l") + 1])
        if not str(transcript).startswith(test_output):
          continue
        results = transcript.parent.parent / "vunit_results"
        written = results.stat().st_mtime
        if ("test_suite_done" in results.read_text() and written > proc.stat().st_mtime
            and time.time() - written > idle_seconds):
          print(f"Ending Questa process {proc.name}: its test finished but the simulator "
                f"did not return ({results.parent.name})", flush=True)
          os.kill(int(proc.name), signal.SIGTERM)
      except (OSError, ValueError):
        pass  # The process or its results file went away


# Only with a simulator per test (--unique-sim): a simulator shared by the tests of a thread
# cannot be ended without losing the tests after it.
if os.environ.get("VUNIT_SIMULATOR") == "modelsim" and args.unique_sim:
  threading.Thread(target=end_stuck_questa, daemon=True,
                   args=(join(abspath(args.output_path), "test_output"),)).start()

###############################
# Main
###############################
vu.main()
