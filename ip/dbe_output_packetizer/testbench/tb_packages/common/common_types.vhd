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
  type byte_array is array (natural range <>) of std_logic_vector(7 downto 0);
  type slv64_array is array (natural range <>) of std_logic_vector(63 downto 0);

  --------------------------------------------
  --------------------------------------------
  -- Constants
  --------------------------------------------
  --------------------------------------------
end package;