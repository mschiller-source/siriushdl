library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

library vunit_lib;
context vunit_lib.vunit_context;

entity tb_cc_bus_ack_sync_1_0 is
  generic (runner_cfg : string);
end entity tb_cc_bus_ack_sync_1_0;

architecture tb_cc_bus_ack_sync_1_0_arch of tb_cc_bus_ack_sync_1_0 is
  
begin
  main : process
  begin
    test_runner_setup(runner, runner_cfg);
    report "Hello world!";
    test_runner_cleanup(runner); -- Simulation ends here
  end process;

uut : entity work.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_data_width              => 32
  ) 
  port map(
    i_clkA            => '0',
    i_reset_clkA      => '0',
    i_data_clkA       => x"00000000",
    i_data_valid_clkA => '0',
    o_data_ready_clkA => open,
    i_clkB            => '0',
    i_reset_clkB      => '0',
    o_data            => open,
    o_data_valid      => open
  ) ;



end architecture tb_cc_bus_ack_sync_1_0_arch;
