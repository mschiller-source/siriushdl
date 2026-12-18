#!/usr/bin/env python3
"""Check that run.py compiles every testbench file, so that none is left out of the runs unnoticed.

Compares the VHDL files in ip/*/testbench that Git tracks with the file patterns in run.py and
sirius_python/compile_siriushdl.py. Run from anywhere: python scripts/check_testbenches.py
"""
import fnmatch
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

# Testbench files that no run compiles yet. Remove a file from this list when run.py adds it;
# do not add new ones without a reason.
NOT_RUN = {
    "ip/aximm_cross_bar/testbench/tb_aximm_crossbar_1_0.vhd": "not adapted to run.py yet",
    "ip/dbe_input_processor/testbench/tb_test_jesd_loopback.vhd": "not adapted to run.py yet",
    "ip/dbe_switch/testbench/tb_egress_port_1_0.vhd": "not adapted to run.py yet",
    "ip/eth_mac_ip_adapter/testbench/tb_eth_mac_ip_adapter_1_0.vhd": "not adapted to run.py yet",
}


def patterns():
    """The file patterns under ip/ that run.py and compile_siriushdl.py add, in any mode."""
    found = set()
    for source in ("run.py", "sirius_python/compile_siriushdl.py"):
        text = (ROOT / source).read_text()
        found.update(re.findall(r"""["'](?:\./)?(ip/[^"']*\.vhd)["']""", text))
    return found


def main():
    tracked = subprocess.run(["git", "ls-files", "ip/*/testbench/*.vhd"], cwd=ROOT, check=True,
                             capture_output=True, text=True).stdout.split()
    # Only the files directly in a testbench directory: below it are generated vendor IP files
    tracked = [name for name in tracked if name.count("/") == 3]
    compiled = patterns()
    missing = [name for name in tracked
               if name not in NOT_RUN and not any(fnmatch.fnmatch(name, pattern) for pattern in compiled)]
    stale = [name for name in NOT_RUN
             if name not in tracked or any(fnmatch.fnmatch(name, pattern) for pattern in compiled)]
    for name in missing:
        print(f"ERROR: {name} is in no run: add it to run.py (add_tb) or, with a reason, to NOT_RUN in {Path(__file__).name}")
    for name in stale:
        print(f"ERROR: {name} is listed in NOT_RUN in {Path(__file__).name} but is compiled by run.py or gone: remove it from the list")
    if missing or stale:
        return 1
    print(f"All {len(tracked)} testbench files are compiled by run.py, except {len(NOT_RUN)} listed as not run yet")
    return 0


if __name__ == "__main__":
    sys.exit(main())
