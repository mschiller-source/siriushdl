--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  cc_toggle_sync
-- Created by: Matthew Schiller
-- Created on: December 12, 2022
-- Description: This block uses an acknowledge-based scheme to pass a signal from one clock domain to another
-- It will require constaints on the underflying gc_sync block to be properly constrained.

--------------------------------------------------------------------------------
-- Copyright NRAO 12/12/2022
--------------------------------------------------------------------------------
--
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library cern_general_cores;


entity cc_pulse_sync_1_0 is
  port(
    i_clkA                  : in std_logic;
    i_clkA_reset            : in std_logic;
    i_input_pulse_clkA      : in std_logic;   -- Clock A
    o_ready_for_pulse_clkA  : out std_logic;  -- '1' ready to transfer a pulse
    o_pulse_ack_clkA        : out std_logic;  -- Pulsed High when Pulse transfered (ready for another!)
    
    i_clkB                  : in std_logic;
    i_clkB_reset            : in std_logic; 
    o_output_pulse_clkB     : out std_logic
  );
end entity cc_pulse_sync_1_0;

architecture cc_pulse_sync_1_0_arch of cc_pulse_sync_1_0 is
  
begin

cc_pulse_inst : entity cern_general_cores.gc_pulse_synchronizer2
  port map(
    clk_in_i    => i_clkA,
    rst_in_n_i  => not(i_clkA_reset),
    clk_out_i   => i_clkB,
    rst_out_n_i => not(i_clkB_reset),
    d_ready_o   => o_ready_for_pulse_clkA,
    d_ack_p_o   => o_pulse_ack_clkA,
    d_p_i       => i_input_pulse_clkA,
    q_p_o       => o_output_pulse_clkB
  ) ;

end architecture cc_pulse_sync_1_0_arch;
