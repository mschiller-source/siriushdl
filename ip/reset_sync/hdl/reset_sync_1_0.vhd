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

    attribute preserve : boolean;
    attribute keep     : boolean;
    attribute maxfan   : integer;

    attribute preserve of arst_sync_pipe : signal is true;
    attribute keep     of arst_sync_pipe : signal is true;
    attribute maxfan   of arst_sync_pipe : signal is 1;
  begin
    p_rst_sync : process(clk,arst)
    begin
      if(arst=rst_act_lvl) then
        arst_sync_pipe <= (others=>rst_act_lvl);
      elsif(clk'event and clk='1') then
        arst_sync_pipe(0) <= not rst_act_lvl;
        for stage in 0 to pipe_depth-2 loop
            arst_sync_pipe(stage+1) <= arst_sync_pipe(stage);
        end loop;
      end if;
    end process;

    arst_sync <= arst_sync_pipe(pipe_depth-1);
  end generate;

end architecture;