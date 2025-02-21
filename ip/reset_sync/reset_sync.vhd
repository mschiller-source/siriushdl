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

entity reset_sync is
  generic (
    rst_act_lvl : std_logic
  );
  port (
    clk       : in  std_logic;
    arst      : in  std_logic;
    arst_sync : out std_logic
  );
end entity;

architecture rtl of reset_sync is
begin

  g_reset_sync : if(true) generate
    signal arst_i     : std_logic;
    signal arst_sync0 : std_logic;
    signal arst_sync1 : std_logic;
    signal arst_sync2 : std_logic;

    attribute preserve : boolean;
    attribute keep     : boolean;
    attribute maxfan   : integer;

    attribute keep of arst_i : signal is true;

    attribute preserve of arst_sync0 : signal is true;
    attribute preserve of arst_sync1 : signal is true;
    attribute preserve of arst_sync2 : signal is true;

    attribute keep of arst_sync0 : signal is true;
    attribute keep of arst_sync1 : signal is true;
    attribute keep of arst_sync2 : signal is true;

    attribute maxfan of arst_sync0 : signal is 1;
    attribute maxfan of arst_sync1 : signal is 1;
    attribute maxfan of arst_sync2 : signal is 1;
  begin
    p_rst_sync : process(clk,arst)
    begin
      -- Assign an internal name for easy wild-carding in the constraints file
      arst_i <= arst;

      if(arst_i=rst_act_lvl) then
        arst_sync0 <= rst_act_lvl;
        arst_sync1 <= rst_act_lvl;
        arst_sync2 <= rst_act_lvl;
      elsif(clk'event and clk='1') then
        arst_sync0 <= not rst_act_lvl;
        arst_sync1 <= arst_sync0;
        arst_sync2 <= arst_sync1;
      end if;
    end process;

    arst_sync <= arst_sync2;
  end generate;


end architecture;