--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  math_casper_wb_fft_dbe_axi_error_consts_pkg_2_0
-- Created by: Matthew Schiller
-- Created on: Jan 6, 2025
-- Description: Error Bit Declarations
--------------------------------------------------------------------------------
-- Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;

package math_casper_wb_fft_dbe_axi_error_consts_pkg_2_0 is
  constant c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_PREBUF_META_FIFO_OVF_OFFSET : Natural := 0;
  constant c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_PREBUF_DATA_FIFO_OVF_OFFSET : Natural := 1;
  constant c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_PREBUF_OUT_FIFO_OVF_OFFSET : Natural := 2;
  constant c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_PREBUF_DATA_FIFO_UF_OFFSET : Natural := 3;
  constant c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_PREBUF_META_FIFO_UF_OFFSET : Natural := 4;
  constant c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_FFT_META_FIFO_OVFA_OFFSET : Natural := 5;
  constant c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_FFT_META_FIFO_UFA_OFFSET : Natural := 6;
  constant c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_FFT_UNEXPECTED_SIZE_OFFSET : Natural := 7;
  constant c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_FFT_META_FIFO_OVFB_OFFSET : Natural := 8;
  constant c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_FFT_DATA_FIFO_OVFB_OFFSET : Natural := 9;
  constant c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_FFT_OUT_FIFO_OVFB_OFFSET : Natural := 10;
  constant c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_FFT_DATA_FIFO_UFB_OFFSET : Natural := 11;
  constant c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_FFT_META_FIFO_UFB_OFFSET : Natural := 12;
  constant c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_POSTBUF_META_FIFO_OVF_OFFSET : Natural := 13;
  constant c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_POSTBUF_DATA_FIFO_OVF_OFFSET : Natural := 14;
  constant c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_POSTBUF_OUT_FIFO_OVF_OFFSET : Natural := 15;
  constant c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_POSTBUF_DATA_FIFO_UF_OFFSET : Natural := 16;
  constant c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_POSTBUF_META_FIFO_UF_OFFSET : Natural := 17;
end package math_casper_wb_fft_dbe_axi_error_consts_pkg_2_0;
