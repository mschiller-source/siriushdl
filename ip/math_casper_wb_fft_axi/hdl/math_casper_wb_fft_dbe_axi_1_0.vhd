--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:   math_casper_wb_fft_dbe_axi_1_0
-- Created by: Matthew Schiller
-- Created on: Feb 27, 2024
-- Description: Converts the DBE Axi "message" format to the FFT format using TUSER
-- Generates a sample counter in Tuser
-- Assumption: AXI Message length is already the FFT size! (eg via dbe_message_resize_1_0 inside the dbe_input_processor_1_0)

--------------------------------------------------------------------------------
-- Copyright NRAO 2/27/2024
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;


library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;
library wb_fft_lib;
use wb_fft_lib.fft_gnrcs_intrfcs_pkg.all;
library common_pkg_lib;
library r2sdf_fft_lib;
use common_pkg_lib.common_pkg.all;
use wb_fft_lib.fft_gnrcs_intrfcs_pkg.all;
use r2sdf_fft_lib.rTwoSDFPkg.all;
use ieee.math_real.all;

entity math_casper_wb_fft_dbe_axi_1_0 is
  Generic
  (
    g_do_fft                    : boolean := true;  --set to false to execute an IFFT
    g_do_dif                    : boolean := true;  --WHen True = do Decimation in Frequency, when False = Do Decimation in Time.
    g_input_has_tstart          : boolean := false;
    g_bitrevoutput              : boolean := true;  -- set to true to apply bit-revorder on output
    g_use_fftshift              : boolean := false; -- when true outputs will be equivalent to matlab fftshift(fft())
    g_use_seperate              : boolean := false;
    --g_input_msb_order           : boolean := true;  -- When true inputs are S0S1S2S3 packed (eg oldest samples is highest bits), when false inputs are S3S2S1S0 packed (latest sample is in highest bit)
    g_output_msb_order          : boolean := true;  -- When true outputs are S0S1S2S3 packed (eg oldest samples is highest bits), when false inputs are S3S2S1S0 packed (latest sample is in highest bit)
    
    g_wb_factor                 : integer := 16;    -- how many samples arrive in parallel
    g_fft_size                  : integer := 8192;
    g_input_width               : integer := 12;
    g_output_width              : integer := 18;
    g_guard_w                   : integer range 0 to 32     := 2;
    g_twiddle_width             : integer range 1 to 32     := 18;
    g_stage_dat_w               : integer range 1 to 32     := 18;
    g_ovflw_behav               : string                    := "SATURATE"; --! = "WRAP" or "SATURATE" will default to WRAP if invalid option used
    g_use_round                 : string                    := "ROUND"; --! = "ROUND" or "TRUNCATE" will default to TRUNCATE if invalid option used
    g_use_mult_round            : string                    := "ROUND";		--! Rounding behaviour "ROUND" or "TRUNCATE"    

    g_meta_fifo_depth           : integer := 16; -- this should >= the maximum latency/g_fft_size of the fft, typically thats like 4 
    g_data_buffsize             : integer := 1024; -- The FFT can not be stopped, 
                                                         --so it could be necessary to make this as large as the 2x(fft_size/g_wb_factor), 
                                                         -- smaller sizes should work if the down stream logic doesn't routinely use Tready
    
    g_data_almost_full_thresh   : integer := 768; -- 1.5*g_fftsize (while g_data_buff_size=2xg_fft_size) is probably the safest, but again in many use cases a much smaller bufer is possible.
    g_async_fifo                : boolean := true; -- set to false if i_in_clk is connected to the same clock as i_out_clk, otherwise true.
    g_use_tid                   : boolean := false;
    g_use_tdest                 : boolean := false;
    g_use_tuser                 : boolean := true; -- The Timestamp is usually contained on Tuser, if this is off, no input Tuser data will be forwarded

    g_fft_cell_to_capture_ts    : natural -- We capture the TS of TUser on a specific sample, to allow the timestamp to be free-flowing on the input
                                           -- for an overlap/save fft this is critical because we have to match the timestamp captured to the timestamp after overlap removal
                                          -- Units are G_WB_FACTOR samples, so you can only capture on 0,16,32,48, etc on a WB_Factor=16 fft.
    
  );
  Port
  (
    i_in_clk                    : in std_logic;
    i_in_reset                  : in std_logic;
    
    -- This will generally come from a register upstream
    i_scale_sched               : in std_logic_vector(31 downto 0);

    i_fft_axis_in               : in t_axi_s_c_to_w;  -- axis worker in from the DBE input processor
    o_fft_axis_in               : out t_axi_s_w_to_c; -- Tready out to DBE input processor
    


    -- Errors on i_in_clk
    o_prebuf_error              : out std_logic_vector(7 downto 0)  := (others => '0');
    o_fft_error_in_clk          : out std_logic_vector(7 downto 0)  := (others => '0');
    o_fft_ovflw                 : out std_logic_vector(31 downto 0) := (others => '0');


    i_out_clk                   : in std_logic;
    i_out_reset                 : in std_logic;

    -- Output TUSER definition
    -- TUser 63:00 = Timestamp
    -- Tuser 95:64 = FFT Cell Count
    -- Tuser >=96 = User generated (will be captured at the start of the packet) 
    o_fft_axis_out              : out t_axi_s_c_to_w;
    i_fft_axis_out              : in t_axi_s_w_to_c;


    -- Errors on i_out_clk
    o_fft_error_out_clk         : out std_logic_vector(7 downto 0)  := (others => '0')



  );
end math_casper_wb_fft_dbe_axi_1_0;

architecture math_casper_wb_fft_dbe_axi_1_0_arch of math_casper_wb_fft_dbe_axi_1_0 is
constant c_tuser_width            : integer := 192+32;
constant c_jesd_out_dlen          : integer := 2*g_wb_factor*(g_input_width);
constant c_jesd_out_tstrb_len     : integer := integer(ceil(real(c_jesd_out_dlen)/8.0));
signal axis_to_prebuf             : t_axi_s_c_to_w(tdata(c_jesd_out_dlen-1 downto 0),tstrb(c_jesd_out_tstrb_len-1 downto 0),tkeep(c_jesd_out_tstrb_len-1 downto 0),tid(i_fft_axis_in.tid'length-1 downto 0),tuser(c_tuser_width-1 downto 0),tdest(i_fft_axis_in.tdest'length-1 downto 0));
signal axis_to_prebuf_tready      : t_axi_s_w_to_c;
signal timestamp_count            : unsigned(63 downto 0);
signal header_capture             : std_logic_vector(127 downto 0); -- this does not include the timestamp, as that's stored seperately.
signal tstart_pending             : std_logic;
signal tready_int                 : std_logic;
signal data_to_fft_axis           : t_axi_s_c_to_w(tdata(c_jesd_out_dlen-1 downto 0),tstrb(c_jesd_out_tstrb_len-1 downto 0),tkeep(c_jesd_out_tstrb_len-1 downto 0),tid(i_fft_axis_in.tid'length-1 downto 0),tuser(c_tuser_width-1 downto 0),tdest(i_fft_axis_in.tdest'length-1 downto 0));
signal data_to_fft_axis_tready    : t_axi_s_w_to_c;
begin

-- Input data starts with a header word, of this format:

-- W0 =>
-- 191    - channel change_flag '0' when channel is changing '1' when channel is stable inpacket.
-- 190     - jesd_link_valid  ('1' when jesd link is valid for all cells in packet)
-- 189:160 - Samples / Packet
-- 159:152 - Transciver ID1 (Q) 0xFF when not used
-- 151:144 - FPGA channel number of starting cell in packet1(Q) 0xFF when not used
-- 143:136 - Transciver ID0 (I)
-- 135:128 - FPGA channel number of starting cell in packet0(I)
-- 127:64  - Sample Count of starting cell
-- 63:32   - SW Provided Epoch Second
-- 31:00   - StreamNumber of the first data sample in packet (could be changing mid packet bit channel_change_n is '0')
-- data is then contained in the AXI streaming message in a format that should be compatiable with g_input_msb_order=false of the underlying FFT streaming block

-- This is converted to the FFT's Tuser method:
    -- Input TUSER definition
    -- TUser 63:00 = Timestamp
    -- Tuser 95:64 = Scale Schedule (gain inside FFT)
    -- Tuser >=96  = 191 downto 128 & 63 downto 00 from header

tready_int            <= axis_to_prebuf_tready.tready;
o_fft_axis_in.tready  <= tready_int;

axi_restructure_proc : process(i_in_clk)
begin
  if rising_edge(i_in_clk) then
    axis_to_prebuf.tstrb      <= (others => '1');
    axis_to_prebuf.tkeep      <= (others => '1');
    axis_to_prebuf.tid        <= i_fft_axis_in.tid;
    axis_to_prebuf.tdest      <= i_fft_axis_in.tdest;
    axis_to_prebuf.tvalid     <= '0';
    if i_fft_axis_in.tvalid='1' and tready_int='1' then
      if i_fft_axis_in.tstart='1' then
        -- initialize timestamp counter to message sample_count
        timestamp_count       <= unsigned(i_fft_axis_in.tdata(127 downto 64));
        header_capture        <= i_fft_axis_in.tdata(191 downto 128) & i_fft_axis_in.tdata(63 downto 00);
        axis_to_prebuf.tvalid <= '0'; -- don't ever pass this word
        tstart_pending        <= '1';
      else
        axis_to_prebuf.tuser  <= header_capture & i_scale_sched & std_logic_vector(timestamp_count);
        timestamp_count       <= timestamp_count + g_wb_factor; -- update this for the next word.
        axis_to_prebuf.tdata  <= i_fft_axis_in.tdata;
        axis_to_prebuf.tstart <= tstart_pending;
        tstart_pending        <= '0';
        axis_to_prebuf.tlast  <= i_fft_axis_in.tlast;
        axis_to_prebuf.tvalid <= '1';
      end if;
    end if;
  end if;
end process axi_restructure_proc;


pre_buffer : entity siriushdl.axis_buffer_1_0
  generic map(
    g_data_buffsize           => 64,
    g_meta_buffsize           => 16,
    g_data_almost_full_thresh => 16,
    g_meta_almost_full_thresh => 8,
    g_axi_mode_input          => false,
    g_tstart_exists           => true,
    g_packet_mode             => false,
    g_max_packet_size         => 512,
    g_use_meta_fifo           => false,
    g_use_tid                 => g_async_fifo,
    g_use_tuser               => g_use_tuser,
    g_use_tdest               => g_use_tdest,
    g_async_fifo              => false
  )
  port map(
    i_axis_wclk               => i_in_clk,
    i_axis_wreset             => i_in_reset,
    i_w00_axis                => axis_to_prebuf,
    o_w00_axis                => axis_to_prebuf_tready, 
    o_meta_fifo_ovf           => o_prebuf_error(0), 
    o_data_fifo_ovf           => o_prebuf_error(1), 
    i_axis_cclk               => i_in_clk,
    i_axis_creset             => i_in_reset,
    o_c00_axis                => data_to_fft_axis,
    i_c00_axis                => data_to_fft_axis_tready,
    o_out_fifo_ovf            => o_prebuf_error(2), 
    o_data_fifo_uf            => o_prebuf_error(3), 
    o_meta_fifo_uf            => o_prebuf_error(4),
    i_read_packet             => '1'
  );

fft_inst : entity work.math_casper_wb_fft_axi_1_0
  generic map(
    g_do_fft                  => g_do_fft,
    g_do_dif                  => g_do_dif,
    g_input_has_tstart        => g_input_has_tstart,
    g_bitrevoutput            => g_bitrevoutput,
    g_use_fftshift            => g_use_fftshift,
    g_use_seperate            => g_use_seperate,
    g_input_msb_order         => false,
    g_output_msb_order        => g_output_msb_order,
    g_wb_factor               => g_wb_factor,
    g_fft_size                => g_fft_size,
    g_input_width             => g_input_width,
    g_output_width            => g_output_width,
    g_guard_w                 => g_guard_w,
    g_twiddle_width           => g_twiddle_width,
    g_stage_dat_w             => g_stage_dat_w,
    g_ovflw_behav             => g_ovflw_behav,
    g_use_round               => g_use_round,
    g_use_mult_round          => g_use_mult_round,
    g_meta_fifo_depth         => g_meta_fifo_depth,
    g_data_buffsize           => g_data_buffsize,
    g_data_almost_full_thresh => g_data_almost_full_thresh,
    g_async_fifo              => g_async_fifo,
    g_use_tid                 => g_use_tid,
    g_use_tdest               => g_use_tdest,
    g_use_tuser               => g_use_tuser,
    g_fft_cell_to_capture_ts  => g_fft_cell_to_capture_ts
  )
  port map(
    i_in_clk                    => i_in_clk,
    i_in_reset                  => i_in_reset,
    i_fft_axis_in               => data_to_fft_axis,
    o_fft_axis_in               => data_to_fft_axis_tready,
    o_meta_fifo_overflow        => o_fft_error_in_clk(0),
    o_meta_fifo_underflow       => o_fft_error_in_clk(1),
    o_fft_input_size_unexpected => o_fft_error_in_clk(2),
    o_ovflw                     => o_fft_ovflw,
    o_meta_fifo_ovf             => o_fft_error_in_clk(3),
    o_data_fifo_ovf             => o_fft_error_in_clk(4),
    i_out_clk                   => i_out_clk,
    i_out_reset                 => i_out_reset,
    o_fft_axis_out              => o_fft_axis_out,
    i_fft_axis_out              => i_fft_axis_out,
    o_out_fifo_ovf              => o_fft_error_out_clk(0),
    o_data_fifo_uf              => o_fft_error_out_clk(1),
    o_meta_fifo_uf              => o_fft_error_out_clk(2)
  );



end architecture math_casper_wb_fft_dbe_axi_1_0_arch;