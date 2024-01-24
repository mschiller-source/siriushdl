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
use IEEE.math_real.all;
library cern_general_cores;

library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;

entity jesd_input_processor_1_0 is
  generic (
      g_out_buff_size               : integer := 1024; -- should be >=2x the g_max_packet_size, but the units are g_output_Samples_wide, so this programs 16,384 samples of storage with default genertics.
      g_max_packet_size             : integer range 1 to 32768 := 512;  -- max packet size in g_output_samples_wide units.. eg this is 8192 with defaults.
      g_1pps_error_threshold        : integer := 4; -- if there is more than 4 cycles of error, assume the 1pps is broken and assert an error output;
      g_channel_num                 : integer := 0;
      g_sample_cnt_width            : integer := 48;
      g_input_samples_wide          : integer := 40;
      g_sample_width                : integer := 12;
      g_output_samples_wide         : integer := 16

  );
  port(
      -- i_j204_rx_clk clock domain!
			i_j204_rx_rst                 : in  std_logic                       := 'X';             -- 
      -- note this block will work best if the RxLink and RxFrame clk are the same we don't support seperate clocks for avst and cmd
      -- That should be possible if the JESD core is operating in the mode that has those the same frequency

			i_j204_rx_clk                 : in  std_logic                       := 'X';             -- 200MHz "Frame" Clock (8GSPS) or 175MHz (7GSPS)


			i_j204c_rx_avst_data          : in  std_logic_vector((g_input_samples_wide*g_sample_width)-1 downto 0);                     
      -- ADC12SJ5200RF JMODE 30 uses a 240/256 format with "tail bits"
      -- Therefore this is a full 64/66 frame across eight lanes.
      -- 12.375Gbps data x 8 lanes = 99Gbit/sec *64/66 = 96gbit/sec
      -- Note it's assumed that this has the oldest sample in the lowest bits.  eg 11:0 = the oldest sample.
			i_j204c_rx_avst_valid         : in  std_logic;                                          -- valid
			o_j204c_rx_avst_ready         : out std_logic                       := 'X';             -- ready
      i_j204c_link_ready            : in  std_logic;
			i_j204c_rx_cmd_data           : in  std_logic_vector(23 downto 0);                      -- CMD data comes in once every MultiBlock -- @suppress "Unused port: i_j204c_rx_cmd_data is not used in siriushdl.jesd_input_processor_1_0(jesd_input_processor_1_0_arch)"
			i_j204c_rx_cmd_valid          : in  std_logic;                                          -- valid
			o_j204c_rx_cmd_ready          : out std_logic                       := 'X';             -- ready

      i_length_of_second_reg        : in  unsigned(31 downto 0)           := x"0BEBC200";     -- The nominal clock rate is 200MHz @8GSPS, however if the external PLLs are changing the sample rate from the nominal sample then this might change.   This will also be lower if operating at 7GSPS
      i_second_delay_time_reg       : in  unsigned(31 downto 0)           := x"0BEBC1C0";     -- Typically 160ns (@8GSPS) less than a second.

      o_pps_error_flag              : out std_logic;
      o_pps_error                   : out signed(31 downto 0);
      o_validated_pps               : out std_logic;

      
      o_pps_arrival_frame           : out unsigned(5 downto 0);
      o_frame_error                 : out std_logic;
      o_predata_fifo_ovf            : out std_logic;

      -- No clock or unknown clock domain sig
      i_pps_no_clock                : in std_logic;

      -- We transition to a faster clock for output data
      i_output_clk                  : in std_logic; -- outputclk at 500MHz (8GSPS) or 437.5 (7GSPS)
      i_out_reset                   : in std_logic;


      --from axi Register
      -- These defines how data is packetized on the output.
      i_force_sync                  : in std_logic;                     -- Software sets this at the bottom of second, eg they might set it at 1:59:59.5 (1/2 second from 2 o'clock) at the top of the second we reset the sample counter  must be set initially to get data flow
      i_sample_at_sync              : in unsigned(g_sample_cnt_width-1 downto 0);
      i_frame_length_init           : in unsigned(15 downto 0);         -- The Frame length allows control of the start and end flags for packets, note when syncing packets could be short or long, and downstream will need to handle that
      i_frame_length                : in unsigned(15 downto 0);         -- typically this will be configured to the FFT overlap size (eg the number of samples actually used) but the first packet should be FFTsize to give the overlap/add algorithm sufficient samples
                                                                        -- therefore the init value will be used for the initial packet after a sync, and regular length will be used for other packets
                                                                        -- When a sync is received, the current packet will be completed. But data will end after that packet and remain off, until the sync is applied.  
      o_width_adapt_error           : out std_logic;
      o_preout_fifo_ovf             : out std_logic;
      o_predata_fifo_uf             : out std_logic;
      o_width_out_fifo_ovf          : out std_logic;   
      o_width_data_fifo_uf          : out std_logic;   
      o_width_data_fifo_ovf         : out std_logic;
      o_outmeta_fifo_ov             : out std_logic;
      o_outdata_fifo_ovf            : out std_logic;

      o_jesd_axis                   : out t_axi_s_c_to_w;
      i_jesd_axis                   : in t_axi_s_w_to_c;
      
      o_outdata_fifo_uf             : out std_logic;
      o_outdataout_fifo_ovf         : out std_logic;
      o_outmeta_fifo_uf             : out std_logic
  );
end entity jesd_input_processor_1_0;

architecture jesd_input_processor_1_0_arch of jesd_input_processor_1_0 is
signal pps_jesd_clk               : std_logic;
constant c_1pps_ring_protection   : integer := 4;
signal pps_jesd_clk_v             : unsigned(c_1pps_ring_protection-1 downto 0);
signal validated_1pps             : std_logic;
signal validated_1pps_d1          : std_logic;
signal pps_count                  : unsigned(31 downto 0);
signal length_of_second           : unsigned(31 downto 0);
signal second_delay_time          : unsigned(31 downto 0);
signal pps_error                  : signed(31 downto 0);
signal internal_1pps              : std_logic;

signal wide_data                  : std_logic_vector((g_input_samples_wide*(g_sample_width+2))-1 downto 0); -- add 1 bit to each sample for 1pps and linkvalid, we treat it as data for simplicity.
constant c_wide_tstrb_length      : integer := integer(ceil(real(g_input_samples_wide*(g_sample_width+2))/8.0)); -- this might not be correct if c_data_length isn't a multiple of 8... think before changing c_data_length....
signal frame_cnt                  : unsigned(5 downto 0);
signal avst_data_en               : std_logic;
signal avst_data                  : std_logic_vector((g_input_samples_wide*g_sample_width)-1 downto 0);
signal cmd_valid                  : std_logic;
signal wide_data_valid            : std_logic;
signal pps_pending                : std_logic;

signal d_to_buffer                : t_axi_s_c_to_w(tdata((g_input_samples_wide*(g_sample_width+2))-1 downto 0),tstrb(c_wide_tstrb_length-1 downto 0),tkeep(c_wide_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal wide_tlast                 : std_logic;
signal axis_to_width_adapt        : t_axi_s_c_to_w(tdata((g_input_samples_wide*(g_sample_width+2))-1 downto 0),tstrb(c_wide_tstrb_length-1 downto 0),tkeep(c_wide_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal axis_to_width_adapt_tready : t_axi_s_w_to_c;

constant c_resize_out_d_length    : integer := g_output_samples_wide*(g_sample_width+2);
constant c_resize_out_tstrb_len   : integer := integer(ceil(real(c_resize_out_d_length)/8.0));

signal resize_out                 : t_axi_s_c_to_w(tdata((c_resize_out_d_length)-1 downto 0),tstrb(c_resize_out_tstrb_len-1 downto 0),tkeep(c_resize_out_tstrb_len-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));

constant c_resize_out_tuser_dlen  : integer := g_output_samples_wide*(g_sample_width);
constant c_resize_tuser_length    : integer := 2*g_output_samples_wide;
constant c_resize_tusout_tstrb_len: integer := integer(ceil(real(c_resize_out_tuser_dlen)/8.0));

signal resize_tuser               : t_axi_s_c_to_w(tdata((c_resize_out_tuser_dlen)-1 downto 0),tstrb(c_resize_tusout_tstrb_len-1 downto 0),tkeep(c_resize_tusout_tstrb_len-1 downto 0),tid(0 downto 0),tuser(c_resize_tuser_length-1 downto 0),tdest(0 downto 0));
signal resize_tuser_tready        : t_axi_s_w_to_c;
signal j204c_link_ready           : std_logic;

signal data_to_output             : t_axi_s_c_to_w(tdata((c_resize_out_tuser_dlen)-1 downto 0),tstrb(c_resize_tusout_tstrb_len-1 downto 0),tkeep(c_resize_tusout_tstrb_len-1 downto 0),tid(7 downto 0),tuser(g_sample_cnt_width downto 0),tdest(0 downto 0));
signal data_to_output_tready      : t_axi_s_w_to_c;
signal sync_pending               : std_logic;
signal shift_data                 : std_logic;
signal currently_running          : std_logic;
signal stored_data                : std_logic_vector((c_resize_out_tuser_dlen/2)-1 downto 0);
signal sample_count               : unsigned(15 downto 0);
signal latched_frame_len_initm1   : unsigned(15 downto 0);
signal latched_frame_len_m1       : unsigned(15 downto 0);
signal first_packet               : std_logic;
signal next_samplenum             : unsigned(g_sample_cnt_width-1 downto 0);
signal sample_at_sync             : unsigned(g_sample_cnt_width-1 downto 0);
begin
assert real(g_input_samples_wide)/real(g_output_samples_wide)=2.5 report "JESD_INPUT_PROCESS: Only 2.5 input/output ratio is supported currently" severity failure;

-- This block DOES NOT ever allow waits back to the JESD core..
o_j204c_rx_cmd_ready    <= '1';
o_j204c_rx_avst_ready   <= '1';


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


pps_delay_proc: process (i_j204_rx_clk)
begin
  if rising_edge(i_j204_rx_clk) then
    -- to simplify 1pps assignment logic we will detect the 1pps rising edge and delay that rising edge some large number of clocks to allow the 1pps to always arrive before the super-frame it applies to
    -- In real hardware, this will mean we typically delay by approximately 1sec-160ns (just under a second)
    -- This code will also implement a 1pps monitoring circuit that will end up in the FPGA status registers
    -- This same code can be used to effect an arbitrary time correction/delay
    -- In addition, because the 1pps could "ring" depending on the signal integerity
    -- we validate that it's been low for at least c_1pps_ring_protection clock cycles, before accepting a rising_edge (eg 1pps)
    pps_jesd_clk_v            <= pps_jesd_clk_v(pps_jesd_clk_v'length-2 downto 0) & pps_jesd_clk;
    validated_1pps            <= '0';
    length_of_second          <= i_length_of_second_reg;
    second_delay_time         <= i_second_delay_time_reg;
    if pps_jesd_clk_v=0 and pps_jesd_clk='1' then
      validated_1pps          <= '1';
      --ignore_error(0)         <= '0';
    end if;
    -- This logic assumes that hold-over is handled upstream by the timing subsystem.  we assume 1pps is reliable here.
    -- while we will detect gross errors and provide error outputs for monitoring
    -- we don't attempt to fix the errors using a pll-like functionality or to implement hold-over in this block
    -- if that functionality is needed, a block above this should be added.
    -- 1pps could still "jitter" a few samples back and forth on the i_j204_rx_clk, but since the "real" 1pps will be found on the data itself, that shouldn't be a problem.
    if validated_1pps='1' then
      pps_count               <= to_unsigned(1,pps_count'length);
      pps_error               <= signed(pps_count) - signed(length_of_second); -- positive error indicates the second was longer than expected, while negative error indicates it was shorter than expected.
    
    elsif pps_count(31 downto 30)="00" then -- don't allow the count to get too large so that the counter doesn't roll over and the error always is in the "right" direction.
      pps_count               <= pps_count + 1;
      
    end if;
    validated_1pps_d1         <= validated_1pps;
    o_pps_error_flag          <= '0';
    o_validated_pps           <= validated_1pps_d1;
    if pps_error>g_1pps_error_threshold or pps_error<(-g_1pps_error_threshold) then
      o_pps_error_flag        <= '1';
    end if;
    o_pps_error               <= pps_error;
    if pps_count(31 downto 30)/="00" then -- if pps count is stopped, trigger an error update.
      pps_error               <= signed(pps_count) - signed(length_of_second); -- go ahead an update the pps_error, which should trigger an error on the next cycle.
    end if;
    --if ignore_error/="00" then
    --  o_pps_error_flag        <= '0';
    --end if;

    internal_1pps             <= '0';
    if pps_count=second_delay_time then
      internal_1pps           <= '1';
      --ignore_error(1)         <= '0';
    end if;

    if i_j204_rx_rst='1' then
      internal_1pps           <= '0';
      pps_count               <= x"FFFFFFFF"; -- default FFFFFFFF which will cause a unique error that can only happen if we NEVER receive a 1pps.
      o_pps_error_flag        <= '0';
      validated_1pps          <= '0';
      pps_jesd_clk_v          <= (others => '1');  -- require some cycles of 0 before any validated 1pps.
      --ignore_error            <= "11";
    end if;
  end if;
end process pps_delay_proc;





-- Timestamping is "interesting" on JESD204.   the 1pps may have an unknown delay relative to the data
-- but if the 1pps is aligned with the rising edge of the sysref  then we know 1pps correponds with the first sample
-- of the multi-frame.  However because the delay is not known relative to the data, that means the 1pps could arrive before or
-- after the relevant sample.  To give the highest margin, we need to figure out where in the multi-frame it arrives.
-- since there are 32 frames of data in a multi-frame, when we detect the 1pps we need to either go back in time or forward in time

-- eg if the 1pps rising edge is at sample 0 of the multi-frame than we'll apply it immediately.
-- if the 1pps is at < <threshold> we'll apply it to 0
-- the the 1pps is at >= <threshold> we'll apply it at the next 0 (eg sample 32)

-- But that logic is tricky.  A simpler approach is to only deal with the future, and if necessary deliberately delay the 1pps to be just before the 1pps data
-- If we assume the 1pps is always early by a few nanoseconds.  then the 1pps will always apply to the next multi-frame which grossly simplifies the logic here.
-- it will mean that we will need to get the delay parameter right, as in effect there is a "setup" and "hold" issue here.
-- We want to delay the 1pps in such a way to get it arriving near the middle of a multi-frame, so it has plenty of margin to apply cleanly.
-- to help with that we'll provide a timing-offset output that software can read.
-- This arbitrary delay to "frame" up the setup and hold, will cause a time offset that will need to applied later, but we can deal with that when we timestamp output data
-- (and it can be calculated during on-sky calibration)
-- The delay logic should be used to get all channels within a multiframe of each other though.

-- A secondary function of the input processor is to convert from 200MHz extremely wide data, to 500MHz data.
-- this can accomplished most simply using an AxiBuffer AND axis_width_adapter
-- To ensure that approach works, and also to store the 1pps, we expand from 12-bit adc data to 13-bits, using 1 bit for 1pps

expand_input_data_proc : process (i_j204_rx_clk)
variable valid_data_arrived : std_logic := '0';
begin
  if rising_edge(i_j204_rx_clk) then
    j204c_link_ready                          <= i_j204c_link_ready;
    if i_j204c_link_ready='1' then
      -- when the link isn't ready force zeros through the data path
      avst_data                               <= i_j204c_rx_avst_data;
      if i_j204c_rx_avst_valid='1' then
        valid_data_arrived                    := '1'; -- once valid data arrives the first time... it will never stop flowing again (until reset)
      end if; 
      avst_data_en                            <= valid_data_arrived; -- ready is always one, so no qualification;
    else
      avst_data                               <= (others => '0');
      avst_data_en                            <= valid_data_arrived;
    end if;
    cmd_valid                                 <= i_j204c_rx_cmd_valid;

    
    
    if internal_1pps='1' then
      o_pps_arrival_frame                     <= frame_cnt;
      pps_pending                             <= '1';
    end if;

    wide_data_valid                           <= avst_data_en;
    if avst_data_en='1' then
      wide_tlast                              <= '0';
      if i_j204c_rx_avst_valid='0' then
        wide_tlast                            <= '1';
      end if;

      for idx in 0 to (g_input_samples_wide-1) loop
        -- resize to 14-bit data adding 2 flags that we can use to indicate data valid state and timing flags
        wide_data(idx*(g_sample_width+2)+g_sample_width+1 downto idx*(g_sample_width+2))  <= "0" & j204c_link_ready & avst_data(idx*g_sample_width+(g_sample_width-1) downto idx*g_sample_width);
      end loop;
      wide_data(g_sample_width+1)             <= pps_pending and cmd_valid; -- indicate the first sample of the frame is pps_pending when cmd_valid='1';
      
      if cmd_valid='1' then -- top of a multi-block!
        pps_pending                           <= '0';
        frame_cnt                             <= to_unsigned(0,frame_cnt'length);
        o_frame_error                         <= '0';
      elsif frame_cnt(frame_cnt'length-1)='0' then -- frame count should go from 0 to 31 and then a new cmd should arrive.  if we flip over to 32, we'll stop counting and that's an error condition.
        frame_cnt                             <= frame_cnt + 1;  
      else
        o_frame_error                         <= '1';
      end if;
      
    end if;
    if i_j204_rx_rst ='1' then
      frame_cnt                               <= to_unsigned(0,frame_cnt'length);
      o_frame_error                           <= '0';
      wide_tlast                              <= '0';
      wide_data_valid                         <= '0';
      pps_pending                             <= '0';
      avst_data_en                            <= '0';
      valid_data_arrived                      := '0';
    end if;
  end if;
end process expand_input_data_proc;

d_to_buffer.tdata                             <= wide_data;
d_to_buffer.tkeep                             <= (others => '1');
d_to_buffer.tstrb                             <= (others => '1');
d_to_buffer.tdest                             <= "0";
d_to_buffer.tid                               <= "0";
d_to_buffer.tuser                             <= "0";
d_to_buffer.tvalid                            <= wide_data_valid;
d_to_buffer.tlast                             <= wide_tlast;

pre_buffer : entity siriushdl.axis_buffer_1_0
  generic map(
    g_data_buffsize           => 32,
    g_meta_buffsize           => 16,
    g_data_almost_full_thresh => 16,
    g_meta_almost_full_thresh => 8,
    g_axi_mode_input          => false,
    g_tstart_exists           => false,
    g_packet_mode             => false,
    g_max_packet_size         => 64,
    g_use_meta_fifo           => false,
    g_use_tid                 => false,
    g_use_tuser               => false,
    g_use_tdest               => false,
    g_async_fifo              => true
  )
  port map(
    i_axis_wclk               => i_j204_rx_clk,
    i_axis_wreset             => i_j204_rx_rst,
    i_w00_axis                => d_to_buffer,
    o_w00_axis                => open, -- we don't support waits at all
    o_meta_fifo_ovf           => open, -- we don't use Meta Fifos
    o_data_fifo_ovf           => o_predata_fifo_ovf,
    i_axis_cclk               => i_output_clk,
    i_axis_creset             => i_out_reset,
    o_c00_axis                => axis_to_width_adapt,
    i_c00_axis                => axis_to_width_adapt_tready,
    o_out_fifo_ovf            => o_preout_fifo_ovf,
    o_data_fifo_uf            => o_predata_fifo_uf,
    o_meta_fifo_uf            => open,
    i_read_packet             => '1'
  );


width_adapt : entity siriushdl.axis_width_adapter_1_0
  generic map(
    g_input_width_tdata       => g_input_samples_wide*(g_sample_width+2),
    g_output_width_tdata      => g_output_samples_wide*(g_sample_width+2),
    g_input_uses_tkeep        => false,
    g_use_tid                 => false,
    g_use_tuser               => false,
    g_use_tdest               => false
  )
  port map(
    i_clk                     => i_output_clk,
    i_reset                   => i_out_reset,
    i_worker_axis             => axis_to_width_adapt,
    o_worker_axis             => axis_to_width_adapt_tready,
    o_controller_axis         => resize_out,
    i_controller_axis         => resize_tuser_tready,
    o_width_adapt_error       => o_width_adapt_error,
    o_out_fifo_ovf            => o_width_out_fifo_ovf,
    o_data_fifo_uf            => o_width_data_fifo_uf,
    o_data_fifo_ovf           => o_width_data_fifo_ovf
  );

create_tuser_proc : process (resize_out)
begin
  for sidx in 0 to g_output_samples_wide-1 loop
    resize_tuser.tdata(sidx*g_sample_width+(g_sample_width-1) downto g_sample_width*sidx) <=  resize_out.tdata(sidx*(g_sample_width+2)+(g_sample_width-1) downto (g_sample_width+2)*sidx);
    -- capture 1pps 
    resize_tuser.tuser(sidx) <= resize_out.tdata(sidx*(g_sample_width+2)+(g_sample_width+1));
    -- capture link_valid flag
    resize_tuser.tuser(sidx+g_output_samples_wide) <= resize_out.tdata((g_sample_width+2)*sidx+(g_sample_width));
  end loop;
  resize_tuser.tdest      <= "0";
  resize_tuser.tid        <= "0";
  resize_tuser.tkeep      <= (others => '1');
  resize_tuser.tstrb      <= (others => '1');
  resize_tuser.tstart     <= 'X';
  resize_tuser.tvalid     <= resize_out.tvalid;
  resize_tuser.tlast      <= resize_out.tlast;
end process create_tuser_proc;
resize_tuser_tready.tready <= '1' when currently_running='0' else data_to_output_tready.tready; -- always set to '1' when not running.



rotate_1pps_and_packetize_proc : process (i_output_clk)


begin
  -- For the next stage of logic, we want to ensure that 1pps is in a particular cell of the packetized data
  -- This will involve a mux that uses the incoming 1pps flag
  -- and shifts the data to place the 1pps in the highest order bits.
  -- This will have the effect of adding a variable delay, to limit the "badness" of that
  -- we'll only do it during "force" sync, as that's the only time we care about where 1pps is.
  if rising_edge(i_output_clk) then
    if i_force_sync='1' then
      sync_pending                <= '1';
    end if;
    sample_at_sync                <= i_sample_at_sync;
    if currently_running='1' then
      data_to_output.tvalid       <= resize_tuser.tvalid;
      if resize_tuser.tvalid='1' and resize_tuser_tready.tready='1' then
        next_samplenum            <= next_samplenum + g_output_samples_wide;
        sample_count              <= sample_count + 1;
        data_to_output.tstart     <= '0';
        data_to_output.tlast      <= '0';
        if sample_count=0 then
          data_to_output.tstart   <= '1';
          data_to_output.tuser(next_samplenum'length-1 downto 0) <= std_logic_vector(next_samplenum);
        elsif first_packet='1' then
          if sample_count=latched_frame_len_initm1 then
            data_to_output.tlast  <= '1';
            sample_count          <= to_unsigned(0,sample_count'length);
            first_packet          <= '0';
          else
            sample_count          <= sample_count + 1;
          end if;
        else
          if sample_count=latched_frame_len_m1 then
            data_to_output.tlast  <= '1';
            sample_count          <= to_unsigned(0,sample_count'length);
            if sync_pending='1' then -- time to stop!
              currently_running   <= '0';
            end if;
          else
            sample_count          <= sample_count + 1;
          end if;          
        end if;

        if shift_data='1' then
          data_to_output.tdata  <= resize_tuser.tdata(resize_tuser.tdata'length/2 -1 downto 0) & stored_data;
          stored_data           <= data_to_output.tdata(data_to_output.tdata'length-1 downto data_to_output.tdata'length/2);

          data_to_output.tvalid <= '1'; -- this data is good to output!
          --data_to_output.tlast  <= '0';
          --data_to_output.tuser(g_sample_cnt_width-1 downto 0) <= std_logic_vector(to_unsigned(0,g_sample_cnt_width)); -- Set 48-bit sample count to 0.
          data_to_output.tuser(g_sample_cnt_width) <= data_to_output.tuser(g_sample_cnt_width) and and(resize_tuser.tuser(g_output_samples_wide+(g_output_samples_wide-1) downto g_output_samples_wide)); -- capture link valid
        else
          data_to_output.tdata  <= resize_tuser.tdata;
          data_to_output.tvalid <= '1'; -- this data is good to output!
          --data_to_output.tlast  <= '0';
          --data_to_output.tuser(g_sample_cnt_width-1 downto 0) <= std_logic_vector(to_unsigned(0,g_sample_cnt_width)); -- Set 48-bit sample count to 0.
          data_to_output.tuser(g_sample_cnt_width) <= data_to_output.tuser(g_sample_cnt_width) and and(resize_tuser.tuser(g_output_samples_wide+(g_output_samples_wide-1) downto g_output_samples_wide)); -- capture link valid
        end if;                     
      end if;
    else
      --when we aren't running if sync is pending, we should look for a 1pps in the data coming in.
      -- because we limit to 2.5 that will occur in either cell 0 (the highest word) or in cell 8 (the middle word)  [assuming a 16 word output scheme]
      if sync_pending='1' and resize_tuser.tvalid='1' and resize_tuser_tready.tready='1' then
        first_packet            <= '1';
        latched_frame_len_initm1<= unsigned(i_frame_length_init) - 1;
        latched_frame_len_m1    <= unsigned(i_frame_length) - 1;
        if resize_tuser.tuser(0) = '1' then -- sync in the proper position!
          shift_data            <= '0';
          currently_running     <= '1';
          data_to_output.tdata  <=  resize_tuser.tdata;
          data_to_output.tstart <= '1';
          data_to_output.tvalid <= '1'; -- this data is good to output!
          data_to_output.tlast  <= '0';
          data_to_output.tuser(g_sample_cnt_width-1 downto 0) <= std_logic_vector(sample_at_sync); -- Set 48-bit sample count to 0.
          next_samplenum        <= sample_at_sync + to_unsigned(g_output_samples_wide, next_samplenum'length);
          data_to_output.tid    <= std_logic_vector(to_unsigned(g_channel_num,data_to_output.tid'length));
          data_to_output.tdest  <= "0";
          data_to_output.tuser(g_sample_cnt_width) <= or (resize_tuser.tuser(g_output_samples_wide+(g_output_samples_wide-1) downto g_output_samples_wide)); -- or
          sample_count          <= to_unsigned(1,sample_count'length);
          sync_pending          <= '0'; -- we've started, sync is no longer pending

        elsif resize_tuser.tuser((g_output_samples_wide/2))='1' then
          shift_data            <= '1';
          -- shift the data over.
          stored_data           <= data_to_output.tdata(data_to_output.tdata'length-1 downto data_to_output.tdata'length/2);
          currently_running     <= '1';
          data_to_output.tstart <= '1';
          data_to_output.tvalid <= '0'; -- this data is not good to output yet!
          data_to_output.tlast  <= '0';
          data_to_output.tuser(g_sample_cnt_width-1 downto 0) <= std_logic_vector(sample_at_sync); -- Set 48-bit sample count to 0.
          data_to_output.tid    <= std_logic_vector(to_unsigned(g_channel_num,data_to_output.tid'length));
          data_to_output.tdest  <= "0";
          data_to_output.tuser(g_sample_cnt_width) <= and (resize_tuser.tuser(g_output_samples_wide+(g_output_samples_wide-1) downto g_output_samples_wide)); -- or
          sample_count          <= to_unsigned(0,sample_count'length);
          next_samplenum        <= sample_at_sync;
          sync_pending          <= '0'; -- we've started, sync is no longer pending
        end if;
      end if;

    end if;
    

    if i_out_reset='1' then
      sync_pending        <= '0';
      currently_running   <= '0';
      data_to_output.tvalid <= '0';
      data_to_output.tstrb <= (others => '1');
      data_to_output.tkeep <= (others => '1');
      first_packet        <= '0';
    end if;

  end if;
end process rotate_1pps_and_packetize_proc;


output_buffer : entity siriushdl.axis_buffer_1_0
  generic map(
    g_data_buffsize           => g_out_buff_size,
    g_meta_buffsize           => 16,
    g_data_almost_full_thresh => 16,
    g_meta_almost_full_thresh => 8,
    g_axi_mode_input          => false,
    g_tstart_exists           => true,
    g_packet_mode             => true,
    g_max_packet_size         => g_max_packet_size,
    g_use_meta_fifo           => true,
    g_use_tid                 => true,
    g_use_tuser               => true,
    g_use_tdest               => false,
    g_async_fifo              => false
  )
  port map(
    i_axis_wclk               => i_output_clk,
    i_axis_wreset             => i_out_reset,
    i_w00_axis                => data_to_output,
    o_w00_axis                => data_to_output_tready, 
    o_meta_fifo_ovf           => o_outmeta_fifo_ov, 
    o_data_fifo_ovf           => o_outdata_fifo_ovf,
    i_axis_cclk               => i_output_clk,
    i_axis_creset             => i_out_reset,
    o_c00_axis                => o_jesd_axis,
    i_c00_axis                => i_jesd_axis,
    o_out_fifo_ovf            => o_outdataout_fifo_ovf,
    o_data_fifo_uf            => o_outdata_fifo_uf,
    o_meta_fifo_uf            => o_outmeta_fifo_uf,
    i_read_packet             => '1'
  );



end architecture jesd_input_processor_1_0_arch;