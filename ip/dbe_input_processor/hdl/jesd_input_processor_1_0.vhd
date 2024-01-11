--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  jesd_input_processor_1_0
-- Created by: Matthew Schiller
-- Created on: Jan 10, 2024
-- Description: The JESD Input Processor accepts a 1pps input as well as the cmd and streaming interface
-- from the JESD 204C/D core
-- The CMD channel is treated as a user input from the JESD input core.  Neither the JESD input or the CMD
-- input ever use the ready signal
--------------------------------------------------------------------------------
-- Copyright NRAO 1/10/2024
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library cern_general_cores;

library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;

entity jesd_input_processor_1_0 is
  port(
			i_j204_rx_rst                 : in  std_logic                      := 'X';             -- 
      -- note this block will work best if the RxLink and RxFrame clk are the same we don't support seperate clocks for avst and cmd
      -- That should be possible if the JESD core is operating in the mode that has those the same frequency

			i_j204_rx_clk                 : in  std_logic                      := 'X';             -- 200MHz "Frame" Clock (8GSPS) or 175MHz (7GSPS)


			i_j204c_rx_avst_data          : in  std_logic_vector(479 downto 0);                    -- ADC12SJ5200RF JMODE 30 uses a 240/256 format with "tail bits"
                                                                                             -- Therefore this is a full 64/66 frame across eight lanes.
      -- 12.375Gbps data x 8 lanes = 99Gbit/sec *64/66 = 96gbit/sec
      -- the Frame clock is thus 400MHz with this port size.
			i_j204c_rx_avst_valid         : in  std_logic;                                         -- valid
			o_j204c_rx_avst_ready         : out std_logic                      := 'X';             -- ready

			i_j204c_rx_cmd_data           : in  std_logic_vector(23 downto 0);                     -- CMD data comes in once every MultiBlock
			i_j204c_rx_cmd_valid          : in  std_logic;                                         -- valid
			o_j204c_rx_cmd_ready          : out std_logic                      := 'X';             -- ready


      -- No clock or unknown clock domain sig
      i_pps_no_clock                : out std_logic;

      -- We transition to a 16 wide output
      i_output_clk                  : out std_logic; -- outputclk at 500MHz (8GSPS) or 437.5 (7GSPS)
      o_samples                     : out signed_array(15 downto 0)(11 downto 0);
      o_samples_valid               : out std_logic;
      o_sample_1pps                 : out std_logic_vector(15 downto 0)

  );
end entity jesd_input_processor_1_0;

architecture jesd_input_processor_1_0_arch of jesd_input_processor_1_0 is
signal pps_jesd_clk     : std_logic;
begin

pps_double_reg : entity cern_general_cores.gc_sync_register
  generic map(
    g_width   => 1
  ) 
  port map(
    clk_i         => i_j204_rx_clk,
    rst_n_a_i     => '1', -- don't reset these
    d_i(0)        => i_pps_no_clock,
    q_o(0)        => pps_jesd_clk
  ) ;

-- Timestamping is "interesting" on JESD204.   the 1pps may have an unknown delay relative to the data
-- but if the 1pps is aligned with the rising edge of the sysref  then we know 1pps correponds with the first sample
-- of the multi-frame.  However because the delay is not known relative to the data, that means the 1pps could arrive before or
-- after the relevant sample.  To give the highest margin, we need to figure out where in the multi-frame it arrives.
-- since there are 32 frames of data in a multi-frame, when we detect the 1pps we need to either go back in time or forward in time

-- eg if the 1pps rising edge is at sample 0 of the multi-frame than we'll apply it immediately.
-- if the 1pps is at < <threshold> we'll apply it to 0
-- the the 1pps is at >= <threshold> we'll apply it at the next 0 (eg sample 32)

-- But that logic is tricky.  A simpler approach is to only deal with the future, and if necessary deliberately delay the 1pps to be just before the 1pps data
-- If we assume the 1pps is always early by a few nanoseconds.  then

-- We probably want to make threshold programmable in case the 1pps "jitters" between 15 and 16. [the default threshold would be 16]
-- in the Jittering case we probably want to pick either 0 or 32 (next multi-frame) and not allow the jitterin


-- To Timestamp the samples we need to keep samples around and tag a sample
-- potentially after the data arrives that is corresponds with 1pps.
-- To accomplish that this block will store at least 1296  (1 multi-frame + 16 samples) samples into block ram
-- 1296x12 = 15,552 bits
-- operating in Intel Mlab, we'd likely target 32x20 mlab mode.  The input width is 480 bits or 40 samples.   because the output wants
-- to be in multiples of 16, we probably should widen even further doing the write to 80 samples, as reading will be more straightforward
-- this will result in 48 MLABs wide, with a necessary depth of just over 16.   But instead we'll implement 30,720 bits (2560 samples)
-- since it fits nicely into mlab memory.
-- We also need to change clock rates, as the JESD core runs pretty slow at 200MHz or so.
-- to save resources down stream we'll upconvert to a 16sample wide bus.


end architecture jesd_input_processor_1_0_arch;