--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- Package that defines technology- and target-specific constants, types, 
-- procedures, and functions for the DBE datapath
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
    use ieee.std_logic_1164.all;

library siriushdl;
    use siriushdl.pkg_sirius_def.f_log2_ceil;
    use siriushdl.pkg_sirius_def.slv_array;
    use siriushdl.data_path_package_common.all;

package data_path_package is
  --------------------------------------------
  --------------------------------------------
  -- Constants
  --------------------------------------------
  --------------------------------------------
  constant min_frame_size_bytes     : natural := 64;
  constant max_frame_size_bytes     : natural := 9600;

  constant num_segs                 : natural := 16;
  constant seg_bus_width            : natural := 1024;

  constant seg_width_bits           : natural := seg_bus_width/num_segs;
  constant seg_width_bytes          : natural := seg_width_bits/8;
  -- +1 to make sure there are enough bits to actually represent the number
  -- E.g. Representing 8 takes 4 bits but f_log2_ceil(8) = 3
  constant eop_empty_bits           : natural := f_log2_ceil((seg_width_bytes-1)+1);

  --------------------------------------------
  --------------------------------------------
  -- Types
  --------------------------------------------
  --------------------------------------------

  -- Based on the TX MAC Segmented Client Interface of the Intel F-Tile Ethernet Hard IP
  -- (tx_mac_ready expected separate from this record)
  type tx_mac_seg_bus_if_record is record
    seg_bus   : seg_bus_if_record;
    error     : std_logic_vector;
    skip_crc  : std_logic_vector;
  end record;

  -- Based on the RX MAC Segmented Client Interface of the Intel F-Tile Ethernet Hard IP
  type rx_mac_seg_bus_if_record is record
    seg_bus   : seg_bus_if_record;
    fcs_error : std_logic_vector;
    error     : slv_array;
    status    : slv_array;
  end record;

  --------------------------------------------
  --------------------------------------------
  -- Procedures
  --------------------------------------------
  --------------------------------------------
  procedure tx_mac_seg_bus_if_null(signal tx_mac_seg_bus_if : out tx_mac_seg_bus_if_record);
  procedure rx_mac_seg_bus_if_null(signal rx_mac_seg_bus_if : out rx_mac_seg_bus_if_record);

end package data_path_package;

package body data_path_package is
  --------------------------------------------
  --------------------------------------------
  -- Procedures
  --------------------------------------------
  --------------------------------------------
  procedure tx_mac_seg_bus_if_null(signal tx_mac_seg_bus_if : out tx_mac_seg_bus_if_record) is
  begin
    seg_bus_if_null(tx_mac_seg_bus_if.seg_bus);
    tx_mac_seg_bus_if.error <= (tx_mac_seg_bus_if.error'range => '0');
    tx_mac_seg_bus_if.skip_crc <= (tx_mac_seg_bus_if.skip_crc'range => '0');
  end procedure;

  procedure rx_mac_seg_bus_if_null(signal rx_mac_seg_bus_if : out rx_mac_seg_bus_if_record) is
  begin
    seg_bus_if_null(rx_mac_seg_bus_if.seg_bus);
    rx_mac_seg_bus_if.fcs_error <= (rx_mac_seg_bus_if.fcs_error'range => '0');
    rx_mac_seg_bus_if.error <= (rx_mac_seg_bus_if.error'range => (rx_mac_seg_bus_if.error(0)'range=>'0'));
    rx_mac_seg_bus_if.status <= (rx_mac_seg_bus_if.status'range => (rx_mac_seg_bus_if.status(0)'range=>'0'));
  end procedure;

end package body data_path_package;