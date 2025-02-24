--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- Package that defines technology- and target-indepndent constants, types, 
-- procedures, and functions for the DBE datapath
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
    use ieee.std_logic_1164.all;
    use ieee.numeric_std.all;

library siriushdl;
    use siriushdl.pkg_sirius_def.f_log2_ceil;
    use siriushdl.pkg_sirius_def.slv_array;

package data_path_package_common is

  --------------------------------------------
  --------------------------------------------
  -- Types
  --------------------------------------------
  --------------------------------------------

  type seg_bus_if_record is record
    data      : slv_array;
    valid     : std_logic;
    inframe   : std_logic_vector;
    eop_empty : slv_array; 
  end record;

  type seg_bus_if_record_array is array (natural range <>) of seg_bus_if_record;

  -- Helpful for creating pipelines of only control signals.
  -- Ideal when a reset isn't needed for packet data but IS needed for control lines
  type seg_bus_if_ctrl_record is record
    valid     : std_logic;
    inframe   : std_logic_vector;
    eop_empty : slv_array; 
  end record;

  type seg_bus_if_ctrl_record_array is array (natural range <>) of seg_bus_if_ctrl_record;

  --------------------------------------------
  --------------------------------------------
  -- Functions
  --------------------------------------------
  --------------------------------------------
  -- Returns an unsigned with length of f_log2_ceil(bytes_per_seg) fewer bits than the pkt_bytes unsigned input
  function bytes_to_segs(pkt_bytes : unsigned; bytes_per_seg : natural) return unsigned;
  -- Returns an unsigned with length of f_log2_ceil(bytes_per_seg) more bits than the pkt_segs unsigned input
  -- Note: segs_to_bytes(...) gives the max possible number of bytes represented by the provided segments
  function segs_to_bytes(pkt_segs : unsigned; bytes_per_seg : natural) return unsigned;

  --------------------------------------------
  --------------------------------------------
  -- Procedures
  --------------------------------------------
  --------------------------------------------
  procedure seg_bus_if_null(signal seg_bus_if : out seg_bus_if_record);
  procedure seg_bus_if_ctrl_null(signal seg_bus_if_ctrl : out seg_bus_if_ctrl_record);


end package data_path_package_common;

package body data_path_package_common is

  --------------------------------------------
  --------------------------------------------
  -- Functions
  --------------------------------------------
  --------------------------------------------
  -- Returns an unsigned with length of f_log2_ceil(bytes_per_seg) fewer bits than the pkt_bytes unsigned input
  function bytes_to_segs(pkt_bytes : unsigned; bytes_per_seg : natural) return unsigned is
    constant bytes_per_seg_log : natural := f_log2_ceil(bytes_per_seg);
    variable pkt_segs          : unsigned(pkt_bytes'left-bytes_per_seg_log downto 0);
  begin
    if(pkt_bytes(bytes_per_seg_log-1 downto 0)/=to_unsigned(0,bytes_per_seg_log))then
        pkt_segs := pkt_bytes(pkt_bytes'left downto bytes_per_seg_log)+1;
    else
        pkt_segs := pkt_bytes(pkt_bytes'left downto bytes_per_seg_log);
    end if;
    return pkt_segs;
  end function;

  -- Returns an unsigned with length of f_log2_ceil(bytes_per_seg) more bits than the pkt_segs unsigned input
  -- Note: segs_to_bytes(...) gives the max possible number of bytes represented by the provided segments
  function segs_to_bytes(pkt_segs : unsigned; bytes_per_seg : natural) return unsigned is
    constant bytes_per_seg_log : natural := f_log2_ceil(bytes_per_seg);
    variable pkt_bytes         : unsigned(pkt_segs'left+bytes_per_seg_log downto 0);
  begin
    pkt_bytes := pkt_segs & resize("0",bytes_per_seg_log);
    return pkt_bytes;
  end function;

  --------------------------------------------
  --------------------------------------------
  -- Procedures
  --------------------------------------------
  --------------------------------------------
  procedure seg_bus_if_null(signal seg_bus_if : out seg_bus_if_record) is
  begin
    seg_bus_if.data(seg_bus_if.data'range)           <= (seg_bus_if.data'range=>(seg_bus_if.data(0)'range=>'0'));
    seg_bus_if.valid                                 <= '0';
    seg_bus_if.inframe(seg_bus_if.inframe'range)     <= (seg_bus_if.inframe'range=>'0');
    seg_bus_if.eop_empty(seg_bus_if.eop_empty'range) <= (seg_bus_if.eop_empty'range=>(seg_bus_if.eop_empty(0)'range=>'0'));
  end procedure;

  procedure seg_bus_if_ctrl_null(signal seg_bus_if_ctrl : out seg_bus_if_ctrl_record) is
  begin
    seg_bus_if_ctrl.valid                                 <= '0';
    seg_bus_if_ctrl.inframe(seg_bus_if_ctrl.inframe'range)     <= (seg_bus_if_ctrl.inframe'range=>'0');
    seg_bus_if_ctrl.eop_empty(seg_bus_if_ctrl.eop_empty'range) <= (seg_bus_if_ctrl.eop_empty'range=>(seg_bus_if_ctrl.eop_empty(0)'range=>'0'));
  end procedure;

end package body data_path_package_common;
