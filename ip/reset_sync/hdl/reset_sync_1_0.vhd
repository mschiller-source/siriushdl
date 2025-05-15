--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- Reset synchronizer
--  - Asynchronous asserts, synchronous deasserts
--  - reset_sync.sdc for constraints
--------------------------------------------------------------------------------
-- Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
  use ieee.std_logic_1164.all;
library cern_general_cores;

entity reset_sync_1_0 is
  generic (
    rst_act_lvl : std_logic;
    pipe_depth  : natural
  );
  port (
    clk       : in  std_logic;
    arst      : in  std_logic;
    arst_sync : out std_logic
  );
end entity;

architecture rtl of reset_sync_1_0 is
begin

  g_reset_sync : if(true) generate
    signal arst_sync_pipe : std_logic_vector(pipe_depth-1 downto 0);
    signal arst_sync_p1 : std_logic;
  begin

  eth_mac_400g_0_sys_clk_srst_sync : entity cern_general_cores.gc_sync_register
    generic map(
      g_no_timing => true,
      g_width     => 1
    )
    port map(
      clk_i     => clk,
      rst_n_a_i => '0',
      d_i(0)    => arst,
      q_o(0)    => arst_sync_p1 
    );

    p_rst_sync : process(clk)
    begin
      if(clk'event and clk='1') then
        arst_sync_pipe(0) <= not rst_act_lvl;
        for stage in 0 to pipe_depth-2 loop
            arst_sync_pipe(stage+1) <= arst_sync_pipe(stage);
        end loop;
        if arst_sync_p1='1' then
          arst_sync_pipe <= (others=>rst_act_lvl);
        end if;
      end if;
    end process;

    arst_sync <= arst_sync_pipe(pipe_depth-1);
  end generate;

end architecture;