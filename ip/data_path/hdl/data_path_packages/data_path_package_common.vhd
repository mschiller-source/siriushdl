---------------------------------------------------------------------------------
-- NRAO nvVLA
---------------------------------------------------------------------------------
-- Package that defines a common set of datapath types independent of target technology
---------------------------------------------------------------------------------
-- Copyright NRAO 11/26/2024
---------------------------------------------------------------------------------
library ieee;
    use ieee.std_logic_1164.all;

library siriushdl;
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
  -- Procedures
  --------------------------------------------
  --------------------------------------------
  procedure seg_bus_if_null(signal seg_bus_if : out seg_bus_if_record);

end package data_path_package_common;

package body data_path_package_common is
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
