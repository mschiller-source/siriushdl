-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:   jesd_mode30_lane_align_1_0
-- Created by: Matthew Schiller
-- Created on: May 20, 2024
-- Description: Implments the JESD204C 64 bit word descrambler
--
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library cern_general_cores;
library siriushdl;
use siriushdl.pkg_sirius_def.all;

entity jesd204c_descrambler64_1_0 is
  generic (
    g_meta_bits               : integer := 2
  );
  port(
    i_clk                     : in  std_logic;
    i_reset                   : in  std_logic;

    i_data                    : in  std_logic_vector(63 downto 0); -- This assumes that the higher level deals with the PHY Interface, and also the 64/66 Parts of the JESD204 Spec and only frame aligned data is presented here.
    i_data_valid              : in  std_logic;
    i_meta_data               : in  std_logic_vector(g_meta_bits-1 downto 0);

    o_data                    : out std_logic_vector(63 downto 0);
    o_data_valid              : out std_logic;
    o_meta_data               : out std_logic_vector(g_meta_bits-1 downto 0)
    
  );
end entity jesd204c_descrambler64_1_0;


architecture jesd204c_descrambler64_1_0_arch of jesd204c_descrambler64_1_0 is

begin
  descrambler_proc: process (i_clk)
  variable scrambler_state  : std_logic_vector(57 downto 0);
  variable scrambler_nstate : std_logic_vector(57 downto 0);
  begin
    if rising_edge(i_clk) then
      o_data_valid                        <= i_data_valid;
      o_meta_data                         <= i_meta_data;
      if i_data_valid='1' then
        for sbit_idx in 63 downto 0 loop

          scrambler_nstate                := i_data(sbit_idx) & scrambler_state(57 downto 01);
          scrambler_nstate(38)            := scrambler_state(39) xor i_data(sbit_idx);
          o_data(sbit_idx)                <= scrambler_state(0) xor i_data(sbit_idx); -- this would normally be the output state, but instead we pipeline it somemore.
          scrambler_state                 := scrambler_nstate;

        end loop;
      end if;
      if i_reset='1' then
        scrambler_state                   := (others => '0');
        scrambler_state(0)                := '1';
      end if;
    end if;
  end process descrambler_proc;
end architecture jesd204c_descrambler64_1_0_arch;
