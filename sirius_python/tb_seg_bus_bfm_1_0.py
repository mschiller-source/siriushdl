################################################################################
# NRAO ngVLA
################################################################################
# VUnit Testbench setup script for the segement bus BFM
################################################################################
# Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
# Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
################################################################################
from vunit import VUnit
import random
import itertools

def tb_seg_bus_bfm_1_0_setup(vu_lib):
  testbench=vu_lib.test_bench("tb_seg_bus_bfm")

  # Testing 400G
  g_seg_bus_width = 1024
  g_num_segs      = 16
  g_rx_rate_tolerance = 0.01

  tx_clk_mhz = 390.625

  test_params_valid_mode = [0, # 0 --> Custom IP Mode: valid only asserted during existance of packet subject to seg_bus_ready source
                            1] # 1 --> Intel Agilex 7 Eth MAC IP Mode: valid derived from delayed copy of seg_bus_ready source

  test_params_frame_len_mode = [2, # 2 --> Random Packet Sizes
                                1] # 1 --> Incrementing Packet Sizes

  test_params_tx_rate_gbps = [-1.0, # -1.0 --> Full bus capacity w/ optimal_packing
                               float(g_seg_bus_width) * tx_clk_mhz / 1.0E3 / 2.0] # Half bus capacity

  test_params_sop_seg_mode = [0, # 0 --> Optimal SOP location
                              1] # 1 --> Random SOP location

  test_params_err_inject_mode = [0, # 0 --> No errors
                                 1, # 1 --> Fixed number of packets with a single bit error (FCS error)
                                 2] # 2 --> Fixed number of packets with an explicit tx_error

  testCases = list(itertools.product(test_params_valid_mode,
                                     test_params_frame_len_mode,
                                     test_params_tx_rate_gbps,
                                     test_params_sop_seg_mode,
                                     test_params_err_inject_mode))

  print(f"{testbench._test_bench.name} Test Case Format: {vu_lib._library_name}.{testbench._test_bench.name}.test_#_test_params(valid_mode, frame_len_mode, tx_rate_gbps, sop_seg_mode, err_inject_mode)")
  for testCaseId in range(len(testCases)):
    valid_mode = testCases[testCaseId][0]
    frame_len_mode = testCases[testCaseId][1]
    tx_rate_gbps = testCases[testCaseId][2]
    sop_seg_mode = testCases[testCaseId][3]
    err_inject_mode = testCases[testCaseId][4]
    testbench.add_config(name=f"test_{testCaseId}_test_params({valid_mode}, {frame_len_mode}, {tx_rate_gbps}, {sop_seg_mode}, {err_inject_mode})",
                         generics=dict(g_seg_bus_width=g_seg_bus_width,
                                       g_num_segs=g_num_segs,
                                       g_rx_rate_tolerance=g_rx_rate_tolerance,
                                       g_test_param_valid_mode=valid_mode,
                                       g_test_param_frame_len_mode=frame_len_mode,
                                       g_test_param_tx_rate_gbps=tx_rate_gbps,
                                       g_test_param_sop_seg_mode=sop_seg_mode,
                                       g_test_param_err_inject_mode=err_inject_mode))