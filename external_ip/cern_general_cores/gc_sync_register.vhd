--------------------------------------------------------------------------------
-- CERN BE-CO-HT
-- General Cores Library
-- https://www.ohwr.org/projects/general-cores
--------------------------------------------------------------------------------
--
-- unit name:   gc_sync_register
--
-- description: Parametrized synchronizer.
--
--------------------------------------------------------------------------------
-- Copyright CERN 2014-2018
--------------------------------------------------------------------------------
-- Copyright and related rights are licensed under the Solderpad Hardware
-- License, Version 2.0 (the "License"); you may not use this file except
-- in compliance with the License. You may obtain a copy of the License at
-- http://solderpad.org/licenses/SHL-2.0.
-- Unless required by applicable law or agreed to in writing, software,
-- hardware and materials distributed under this License is distributed on an
-- "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express
-- or implied. See the License for the specific language governing permissions
-- and limitations under the License.
--------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;

entity gc_sync_register is
  generic (
    g_no_timing : boolean := false;
    g_width : integer);
  port (
    clk_i     : in  std_logic;
    rst_n_a_i : in  std_logic; -- @suppress "Unused port: rst_n_a_i is not used in cern_general_cores.gc_sync_register(rtl)"
    d_i       : in  std_logic_vector(g_width-1 downto 0);
    q_o       : out std_logic_vector(g_width-1 downto 0));

end gc_sync_register;

-- make Altera Quartus quiet regarding unknown attributes:
-- altera message_off 10335

architecture rtl of gc_sync_register is

  attribute keep                        : string;
  attribute keep of clk_i               : signal is "true"; -- @suppress "Clock signal 'clk_i' not used as clock"
  attribute keep_hierarchy        : string;
  attribute keep_hierarchy of rtl : architecture is "true";
  
  attribute async_reg                        : string;
  attribute shreg_extract                        : string;
  attribute preserve: boolean; 

begin
use_timing : if g_no_timing=false generate
  gc_sync_reg_block : block
    signal gc_sync_register_in : std_logic_vector(g_width-1 downto 0);
    signal sync0, sync1,sync2  : std_logic_vector(g_width-1 downto 0);

    
    attribute shreg_extract of gc_sync_register_in : signal is "no";
    attribute shreg_extract of sync0               : signal is "no";
    attribute shreg_extract of sync1               : signal is "no";


    attribute keep of gc_sync_register_in : signal is "true";
    attribute keep of sync0               : signal is "true";
    attribute keep of sync1               : signal is "true";
    attribute keep of sync2              : signal is "true";
    attribute preserve of sync0: signal is true;
    attribute preserve of sync1: signal is true;
    attribute preserve of sync2: signal is true;

    attribute async_reg of gc_sync_register_in : signal is "true";
    attribute async_reg of sync0               : signal is "true";
    attribute async_reg of sync1               : signal is "true";
    attribute async_reg of sync2               : signal is "true";
  begin
    process(clk_i)
    begin
      if rising_edge(clk_i) then
        sync0 <= gc_sync_register_in;
        sync1 <= sync0;
        sync2 <= sync1;
      end if;
    end process;
    
    gc_sync_register_in <= d_i;
    q_o                 <= sync2;

  end block;
else generate
  -- when this get's generated we ONLY false path the block and don't do a data delay constraint
  gc_sync_reg_blocknotiming : block
    signal gc_sync_register_in : std_logic_vector(g_width-1 downto 0);
    signal sync0, sync1,sync2  : std_logic_vector(g_width-1 downto 0);

    
    attribute shreg_extract of gc_sync_register_in : signal is "no";
    attribute shreg_extract of sync0               : signal is "no";
    attribute shreg_extract of sync1               : signal is "no";


    attribute keep of gc_sync_register_in : signal is "true";
    attribute keep of sync0               : signal is "true";
    attribute keep of sync1               : signal is "true";
    attribute keep of sync2              : signal is "true";
    attribute preserve of sync0: signal is true;
    attribute preserve of sync1: signal is true;
    attribute preserve of sync2: signal is true;

    attribute async_reg of gc_sync_register_in : signal is "true";
    attribute async_reg of sync0               : signal is "true";
    attribute async_reg of sync1               : signal is "true";
    attribute async_reg of sync2               : signal is "true";
  begin
    process(clk_i)
    begin
      if rising_edge(clk_i) then
        sync0 <= gc_sync_register_in;
        sync1 <= sync0;
        sync2 <= sync1;
      end if;
    end process;
    
    gc_sync_register_in <= d_i;
    q_o                 <= sync2;

  end block;
end generate;


  
end rtl;
