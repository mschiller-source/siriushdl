library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library siriushdl;
use siriushdl.pkg_sirius_def;
package jesd_input_pkg_1_0 is
  type t_dbe_jesd_input_cmd is record
    force_1pps_sync         : std_logic; -- to '1' to force 1pps sync to the given sample count otherwise it is assumes that is the desired "switch point".  Automatically assumed if not currently running
    sample_number           : unsigned(63 downto 0); -- Sample number to force 1pps sync to on the new channel (if not initially synced, or force sync='1').  Also the change over sample number
    stream_number           : unsigned(31 downto 0); -- stream number of new channel
    epoch_second            : unsigned(31 downto 0);
    fpga_channel_num_for_cmd: unsigned(7 downto 0);
  end record t_dbe_jesd_input_cmd;

end package jesd_input_pkg_1_0;
