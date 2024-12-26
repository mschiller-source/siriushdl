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

entity jesd204c_crc12_1_0 is
  port(
    i_clk                     : in  std_logic;
    i_reset                   : in  std_logic;

    i_data                    : in  std_logic_vector(63 downto 0); -- This assumes that the higher level deals with the PHY Interface, and also the 64/66 Parts of the JESD204 Spec and only frame aligned data is presented here.
    i_data_valid              : in  std_logic;
    i_data_start              : in  std_logic;
    i_data_end                : in  std_logic;

    i_bit_rev_crc_in          : in std_logic;
    
    o_frame_crc               : out std_logic_vector(11 downto 0);
    o_frame_crc_valid         : out std_logic
    
  );
end entity jesd204c_crc12_1_0;


architecture jesd204c_crc12_1_0_arch of jesd204c_crc12_1_0 is
signal crc_valid              : std_logic;

begin
  crc_proc: process (i_clk)
  variable crc_state  : std_logic_vector(11 downto 0);
  variable crc_nstate : std_logic_vector(11 downto 0);
  variable in_data    : std_logic;
  begin
    if rising_edge(i_clk) then
      crc_valid           <= i_data_end and i_data_valid;
      o_frame_crc_valid   <= '0';
      if crc_valid ='1' then
        o_frame_crc       <= crc_state;
        o_frame_crc_valid <= '1';
      end if;

      if i_data_valid='1' then
        if i_data_start='1' then
          crc_state     := (others => '0');
        end if;
        if i_bit_rev_crc_in='0' then
          for sbit_idx in 63 downto 0 loop
            in_data       := crc_state(11) xor i_data(sbit_idx); 
            crc_nstate(0) := in_data;
            crc_nstate(1) := in_data xor crc_state(0);
            crc_nstate(2) := in_data xor crc_state(1);
            crc_nstate(3) := in_data xor crc_state(2);
            crc_nstate(4) := crc_state(3);
            crc_nstate(5) := crc_state(4);
            crc_nstate(6) := crc_state(5);
            crc_nstate(7) := crc_state(6);
            crc_nstate(8) := in_data xor crc_state(7);
            crc_nstate(9) := in_data xor crc_state(8);
            crc_nstate(10):= crc_state(9);
            crc_nstate(11):= crc_state(10);
            crc_state     := crc_nstate;
          end loop;
        else
          for sbit_idx in 0 to 63 loop
            in_data       := crc_state(11) xor i_data(sbit_idx); 
            crc_nstate(0) := in_data;
            crc_nstate(1) := in_data xor crc_state(0);
            crc_nstate(2) := in_data xor crc_state(1);
            crc_nstate(3) := in_data xor crc_state(2);
            crc_nstate(4) := crc_state(3);
            crc_nstate(5) := crc_state(4);
            crc_nstate(6) := crc_state(5);
            crc_nstate(7) := crc_state(6);
            crc_nstate(8) := in_data xor crc_state(7);
            crc_nstate(9) := in_data xor crc_state(8);
            crc_nstate(10):= crc_state(9);
            crc_nstate(11):= crc_state(10);
            crc_state     := crc_nstate;
          end loop;
        end if;       
      end if;
      if i_reset='1' then
        crc_state                         := (others => '0');
        o_frame_crc_valid                 <= '0';
      end if;
    end if;
  end process crc_proc;
end architecture jesd204c_crc12_1_0_arch;
