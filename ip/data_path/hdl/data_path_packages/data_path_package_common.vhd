---------------------------------------------------------------------------------
-- NRAO nvVLA
---------------------------------------------------------------------------------
-- Package that defines a common set of datapath types independent of target technology
---------------------------------------------------------------------------------
-- Copyright NRAO 11/26/2024
---------------------------------------------------------------------------------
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

  --------------------------------------------
  --------------------------------------------
  -- Functions
  --------------------------------------------
  --------------------------------------------
  function bytes_to_segs(pkt_bytes : unsigned; bytes_per_seg : natural) return unsigned;

  --------------------------------------------
  --------------------------------------------
  -- Procedures
  --------------------------------------------
  --------------------------------------------
  procedure seg_bus_if_null(signal seg_bus_if : out seg_bus_if_record);


end package data_path_package_common;

package body data_path_package_common is

  --------------------------------------------
  --------------------------------------------
  -- Functions
  --------------------------------------------
  --------------------------------------------
  function bytes_to_segs(pkt_bytes : unsigned; bytes_per_seg : natural) return unsigned is
    constant bytes_per_seg_log : natural := f_log2_ceil(bytes_per_seg);
  begin
    if(pkt_bytes(bytes_per_seg_log-1 downto 0)/=to_unsigned(0,bytes_per_seg_log))then
        return resize(pkt_bytes(pkt_bytes'left downto bytes_per_seg_log)+1,pkt_bytes'length);
    else
        return resize(pkt_bytes(pkt_bytes'left downto bytes_per_seg_log),pkt_bytes'length);
    end if;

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

end package body data_path_package_common;
