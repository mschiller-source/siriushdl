library ieee;
  use ieee.std_logic_1164.all;

package common_types is
  
  --------------------------------------------
  --------------------------------------------
  -- Types
  --------------------------------------------
  --------------------------------------------
  type natural_array is array (natural range<>) of natural;
  
  -- SLV-based types
  type slv2_array is array (natural range <>) of std_logic_vector(2 downto 0);
  type slv3_array is array (natural range <>) of std_logic_vector(3 downto 0);
  type slv8_array is array (natural range <>) of std_logic_vector(7 downto 0);
  subtype byte_array is slv8_array;
  type slv64_array is array (natural range <>) of std_logic_vector(63 downto 0);

  --------------------------------------------
  --------------------------------------------
  -- Constants
  --------------------------------------------
  --------------------------------------------
end package;