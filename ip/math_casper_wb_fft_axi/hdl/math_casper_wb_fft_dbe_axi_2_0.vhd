--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  math_casper_wb_fft_dbe_axi_2_0
-- Created by: Matthew Schiller
-- Created on: Jan 6, 2025
-- Description: Converts the DBE Axi "message" format to the FFT format using TUSER
-- Generates a sample counter in Tuser as required by the math_casper_wb_fft_axi_1_0 block
-- Converts back from the Tuser format to the AXI message format.
-- Assumption: AXI Message length is already the FFT size! (eg via dbe_message_resize_1_0  inside the dbe_input_processor_1_0, or via the overlap buffer)


--------------------------------------------------------------------------------
-- Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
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
use work.math_casper_wb_fft_dbe_axi_error_consts_pkg_2_0.all; 
use siriushdl.dbe_subband_generator_pkg_1_0.all;

entity math_casper_wb_fft_dbe_axi_2_0 is
  Generic
  (
    g_do_fft                    : boolean := true;  --set to false to execute an IFFT
    g_do_dif                    : boolean := true;  --WHen True = do Decimation in Frequency, when False = Do Decimation in Time.
    g_input_has_tstart          : boolean := false;
    g_bitrevoutput              : boolean := true;  -- set to true to apply bit-revorder on output
    g_use_fftshift              : boolean := false; -- when true outputs will be equivalent to matlab fftshift(fft())
    g_use_seperate              : boolean := false;
    g_input_msb_order           : boolean := false;  -- When true inputs are S0S1S2S3 packed (eg oldest samples is highest bits), when false inputs are S3S2S1S0 packed (latest sample is in highest bit)
    g_output_msb_order          : boolean := false;  -- When true outputs are S0S1S2S3 packed (eg oldest samples is highest bits), when false inputs are S3S2S1S0 packed (latest sample is in highest bit)
    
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
    g_use_tid                   : boolean := false;
    g_use_tdest                 : boolean := false;


    g_fft_cell_to_capture_ts    : natural -- We capture the TS of TUser on a specific sample, to allow the timestamp to be free-flowing on the input
                                           -- for an overlap/save fft this is critical because we have to match the timestamp captured to the timestamp after overlap removal
                                          -- Units are G_WB_FACTOR samples, so you can only capture on 0,16,32,48, etc on a WB_Factor=16 fft.
                                              
    
  );
  Port
  (

    
    i_aximm_clk                 : in    std_logic;
    i_aximm_reset               : in    std_logic; -- positive asserted reset!    
    o_fft_errors_axi_clk        : out   std_logic_vector(31 downto 0);
    o_fft_overflow_aximm        : out   std_logic_vector(31 downto 0);
    i_in_clk                    : in std_logic;
    i_in_reset                  : in std_logic;
    
    -- This will generally come from a register upstream

    i_fft_axis_in               : in t_axi_s_c_to_w;  -- axis worker in from the DBE input processor TUSER is NOT forwarded.
    o_fft_axis_in               : out t_axi_s_w_to_c; -- Tready out to DBE input processor
    



    o_fft_axis_out              : out t_axi_s_c_to_w;
    i_fft_axis_out              : in t_axi_s_w_to_c;

    o_live_overflow_flag        : out std_logic;
    o_live_sample_lost          : out std_logic
  );
end math_casper_wb_fft_dbe_axi_2_0;

architecture math_casper_wb_fft_dbe_axi_2_0_arch of math_casper_wb_fft_dbe_axi_2_0 is
constant c_tuser_width            : integer := c_dbe_subg_header_width+32;
constant c_jesd_out_dlen          : integer := 2*g_wb_factor*(g_input_width);
constant c_jesd_out_tstrb_len     : integer := integer(ceil(real(c_jesd_out_dlen)/8.0));
signal axis_to_prebuf             : t_axi_s_c_to_w(tdata(c_jesd_out_dlen-1 downto 0),tstrb(c_jesd_out_tstrb_len-1 downto 0),tkeep(c_jesd_out_tstrb_len-1 downto 0),tid(i_fft_axis_in.tid'length-1 downto 0),tuser(c_tuser_width-1 downto 0),tdest(i_fft_axis_in.tdest'length-1 downto 0));
signal axis_to_prebuf_tready      : t_axi_s_w_to_c;
signal timestamp_count            : unsigned(63 downto 0);
signal header_capture             : std_logic_vector(c_dbe_subg_header_width-65 downto 0); -- this does not include the timestamp, as that's stored seperately.
--signal tstart_pending             : std_logic;
signal tready_int                 : std_logic;
signal data_to_fft_axis           : t_axi_s_c_to_w(tdata(c_jesd_out_dlen-1 downto 0),tstrb(c_jesd_out_tstrb_len-1 downto 0),tkeep(c_jesd_out_tstrb_len-1 downto 0),tid(i_fft_axis_in.tid'length-1 downto 0),tuser(c_tuser_width-1 downto 0),tdest(i_fft_axis_in.tdest'length-1 downto 0));
signal data_to_fft_axis_tready    : t_axi_s_w_to_c;
signal scale_sched_inclk          : std_logic_vector(31 downto 0);


signal inclk_error                : std_logic_vector(c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_FFT_DATA_FIFO_OVFB_OFFSET downto c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_PREBUF_META_FIFO_OVF_OFFSET);
signal oclk_error                 : std_logic_vector(c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_POSTBUF_META_FIFO_UF_OFFSET downto c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_FFT_OUT_FIFO_OVFB_OFFSET);
signal fft_errors                 : std_logic_vector(31 downto 0) := (others => '0');
signal fft_overflow_in_clk        : std_logic_vector(31 downto 0) := (others => '0');
--signal fft_overflow_aximm         : std_logic_vector(31 downto 0) := (others => '0');
constant c_words_per_packet       : integer := (g_fft_size/g_wb_factor);
signal word_counter               : integer range 0 to (c_words_per_packet-1);

constant c_out_data_width               : integer := g_output_width*2*g_wb_factor;
constant c_out_tstrb_tkeep_length       : integer := integer(ceil(real(c_out_data_width)/8.0)); -- this might not be correct if c_data_length isn't a multiple of 8... think before changing c_data_length....


signal fft_axis_out               : t_axi_s_c_to_w(tdata(c_out_data_width-1 downto 0),tstrb(c_out_tstrb_tkeep_length-1 downto 0),tkeep(c_out_tstrb_tkeep_length-1 downto 0),tid(i_fft_axis_in.tid'length-1 downto 0),tuser(c_tuser_width-1 downto 0),tdest(i_fft_axis_in.tdest'length-1 downto 0));
signal fft_axis_out_tready        : t_axi_s_w_to_c;
signal axis_to_postbuf            : t_axi_s_c_to_w(tdata(c_out_data_width-1 downto 0),tstrb(c_out_tstrb_tkeep_length-1 downto 0),tkeep(c_out_tstrb_tkeep_length-1 downto 0),tid(i_fft_axis_in.tid'length-1 downto 0),tuser(0 downto 0),tdest(i_fft_axis_in.tdest'length-1 downto 0));
signal axis_to_postbuf_tready     : t_axi_s_w_to_c;
--signal temp_data                  : std_logic_vector(c_out_data_width-1 downto 0);
--signal tready_out_temp            : std_logic;
signal validated_out_tvalid       : std_logic;
--signal fft_overflow_latched       : std_logic;
--signal send_trailer               : std_logic;
signal sample_loss                : std_logic;
signal trailer_fifo_wdata         : std_logic_vector(c_dbe_subg_footer_width-1 downto 0);
signal trailer_fifo_write         : std_logic;
signal trailer_fifo_read          : std_logic;
signal trailer_fifo_rdata         : std_logic_vector(c_dbe_subg_footer_width-1 downto 0);
signal fft_overflow_latched_cur   : std_logic;
signal fft_overflow_latched_prev  : std_logic_vector(1 downto 0);
signal sample_loss_latched        : std_logic_vector(3 downto 0);


signal packet_tdata               : std_logic_vector(c_out_data_width-1 downto 0);
signal dfifo_almost_full          : std_logic;
signal packet_rden                : std_logic;
signal packet_tdata_valid         : std_logic;
signal tuser_latch                : std_logic_vector(c_tuser_width-1 downto 0);
signal dfifo_almost_empty         : std_logic;
constant c_packet_size            : integer := (g_fft_size/g_wb_factor);
signal tuser_latched : std_logic;
signal packet_count               : integer range 0 to c_packet_size+1;
type t_fifo_sm is (idle,send_header,wait_for_data,reading_fifo,read_slowA,read_slowB,read_slowC,send_trailer);
signal fifo_sm                    : t_fifo_sm;
signal trailer_fifo_rvalid        : std_logic;
signal dfifo_empty                : std_logic;




begin

o_fft_errors_axi_clk              <= fft_errors;

-- Input data starts with a header word as documented in the dbe_subband_generator_pkg_1_0 package


o_fft_axis_in.tready  <= tready_int;
assert g_bitrevoutput report  "AXI block does not support bitrevourder yet, must enable bitrevoutput to get normal mode" severity Failure;
assert i_fft_axis_in.tdata'length>=c_dbe_subg_header_width report "math_casper_wb_fft_dbe_axi_2_0_arch: Data must be at least as wide as a subband generator header" severity Failure;
assert c_out_data_width>=c_dbe_subg_header_width report "math_casper_wb_fft_dbe_axi_2_0_arch: Output Data must be at least as wide as a subband generator header" severity Failure;
axi_restructure_proc : process(i_in_clk)
--variable input_header : t_dbe_subg_hdr;


begin
  if rising_edge(i_in_clk) then
    
    axis_to_prebuf.tstrb      <= (others => '1');
    axis_to_prebuf.tkeep      <= (others => '1');
    axis_to_prebuf.tid        <= i_fft_axis_in.tid;
    axis_to_prebuf.tdest      <= i_fft_axis_in.tdest;
    --
    axis_to_prebuf.tstart     <= '0';
    axis_to_prebuf.tlast      <= '0';
    axis_to_prebuf.tvalid     <= '0';
    trailer_fifo_write        <= '0';
    tready_int                <= axis_to_prebuf_tready.tready;
    if i_fft_axis_in.tvalid='1' and tready_int='1' then
      
      if i_fft_axis_in.tstart='1' then
        if word_counter>0 then
          sample_loss         <= '1';
        end if;
        -- initialize timestamp counter to message sample_count
        timestamp_count       <= unsigned(i_fft_axis_in.tdata(c_dbe_subg_hdr_sampnum_msb downto c_dbe_subg_hdr_sampnum_lsb));
        if g_do_fft then
          scale_sched_inclk   <= std_logic_vector(resize(unsigned(i_fft_axis_in.tdata(c_dbe_subg_hdr_fft_scale_sched_msb downto c_dbe_subg_hdr_fft_scale_sched_lsb)),32));
        else
          scale_sched_inclk   <= std_logic_vector(resize(unsigned(i_fft_axis_in.tdata(c_dbe_subg_hdr_ifft_scale_sched_msb downto c_dbe_subg_hdr_ifft_scale_sched_lsb)),32));
        end if;
        header_capture        <= i_fft_axis_in.tdata(c_dbe_subg_header_width-1 downto c_dbe_subg_hdr_fpga_chn_num_0_lsb) & i_fft_axis_in.tdata(c_dbe_subg_hdr_epoch_msb downto c_dbe_subg_hdr_stream_number_lsb);
        axis_to_prebuf.tvalid <= '0'; -- don't ever pass this word
        --tstart_pending        <= '1';
      elsif i_fft_axis_in.tlast='1' then
        -- This is the trailer word which we capture for use later
        trailer_fifo_write    <= '1';
        trailer_fifo_wdata    <= i_fft_axis_in.tdata(c_dbe_subg_footer_width-1 downto 0);
        if g_do_fft then
          trailer_fifo_wdata(c_dbe_subg_ftr_fft_sampleloss)  <= sample_loss;
          sample_loss         <= '0';
        else
          trailer_fifo_wdata(c_dbe_subg_ftr_ifft_sampleloss) <= sample_loss;
          sample_loss         <= '0';
        end if;    
        -- and suppress this word to the actual fft
        axis_to_prebuf.tvalid <= '0';
        -- The tlast should've been generated by the counter below
      else
        axis_to_prebuf.tuser  <= header_capture & scale_sched_inclk & std_logic_vector(timestamp_count);
        --timestamp_count       <= timestamp_count + g_wb_factor; -- update this for the next word.
        axis_to_prebuf.tdata  <= i_fft_axis_in.tdata;
      
        --axis_to_prebuf.tstart <= tstart_pending;
        --tstart_pending        <= '0';
        --axis_to_prebuf.tlast  <= i_fft_axis_in.tlast;
        axis_to_prebuf.tvalid <= '1';
        if word_counter=0 then
          axis_to_prebuf.tstart     <= '1';
        end if;
        if word_counter=(c_words_per_packet-1) then
          axis_to_prebuf.tlast      <= '1';
          word_counter              <= 0;
        else
          word_counter              <= word_counter + 1;
        end if;
      end if;
    end if;
    if i_in_reset='1' then
      word_counter              <= 0;
      axis_to_prebuf.tvalid     <= '0';
      sample_loss               <= '0';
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
    g_axi_mode_output         => false,
    g_tstart_exists           => true,
    g_packet_mode             => false,
    g_max_packet_size         => g_fft_size/g_wb_factor,
    g_use_meta_fifo           => false,
    g_use_tid                 => g_use_tid,
    g_use_tuser               => true,
    g_use_tdest               => g_use_tdest,
    g_async_fifo              => false
  )
  port map(
    i_axis_wclk               => i_in_clk,
    i_axis_wreset             => i_in_reset,
    i_w00_axis                => axis_to_prebuf,
    o_w00_axis                => axis_to_prebuf_tready, 
    o_meta_fifo_ovf           => inclk_error(c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_PREBUF_META_FIFO_OVF_OFFSET), 
    o_data_fifo_ovf           => inclk_error(c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_PREBUF_DATA_FIFO_OVF_OFFSET), 
    i_axis_cclk               => i_in_clk,
    i_axis_creset             => i_in_reset,
    o_c00_axis                => data_to_fft_axis,
    i_c00_axis                => data_to_fft_axis_tready,
    o_out_fifo_ovf            => inclk_error(c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_PREBUF_OUT_FIFO_OVF_OFFSET), 
    o_data_fifo_uf            => inclk_error(c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_PREBUF_DATA_FIFO_UF_OFFSET), 
    o_meta_fifo_uf            => inclk_error(c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_PREBUF_META_FIFO_UF_OFFSET),
    i_read_packet             => '1'
  );

fft_inst : entity work.math_casper_wb_fft_axi_2_0
  generic map(
    g_do_fft                  => g_do_fft,
    g_do_dif                  => g_do_dif,
    g_input_has_tstart        => g_input_has_tstart,
    g_implement_count_chks    => false, -- trust the DBE to generate busses properly
    --g_bitrevoutput            => g_bitrevoutput,
    g_use_fftshift            => g_use_fftshift,
    g_use_seperate            => g_use_seperate,
    g_input_msb_order         => g_input_msb_order,
    g_output_msb_order        => g_output_msb_order,
    g_axi_mode_input          => False, -- note axis input uses "tready" as a wait signal, not a true tready
    g_axi_mode_output         => False,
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
    g_async_fifo              => false,
    g_use_tid                 => g_use_tid,
    g_use_tdest               => g_use_tdest,
    g_use_tuser               => true,
    g_fft_cell_to_capture_ts  => g_fft_cell_to_capture_ts
  )
  port map(
    i_in_clk                    => i_in_clk,
    i_in_reset                  => i_in_reset,
    i_fft_axis_in               => data_to_fft_axis, -- note we know that the axi_2_0 block doesn't require full axi eg doesn't require Tready to immediately stop data flow.
    o_fft_axis_in               => data_to_fft_axis_tready,
    o_meta_fifo_overflow        => inclk_error(c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_FFT_META_FIFO_OVFA_OFFSET),
    o_meta_fifo_underflow       => inclk_error(c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_FFT_META_FIFO_UFA_OFFSET),
    o_fft_input_size_unexpected => inclk_error(c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_FFT_UNEXPECTED_SIZE_OFFSET),
    o_ovflw                     => fft_overflow_in_clk,
    o_meta_fifo_ovf             => inclk_error(c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_FFT_META_FIFO_OVFB_OFFSET),
    o_data_fifo_ovf             => inclk_error(c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_FFT_DATA_FIFO_OVFB_OFFSET),
    i_out_clk                   => i_in_clk,
    i_out_reset                 => i_in_reset,
    o_fft_axis_out              => fft_axis_out,
    i_fft_axis_out              => fft_axis_out_tready,
    o_out_fifo_ovf              => oclk_error(c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_FFT_OUT_FIFO_OVFB_OFFSET),
    o_data_fifo_uf              => oclk_error(c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_FFT_DATA_FIFO_UFB_OFFSET),
    o_meta_fifo_uf              => oclk_error(c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_FFT_META_FIFO_UFB_OFFSET)
  );

  fft_axis_out_tready.tready  <= not(dfifo_almost_full) and axis_to_postbuf_tready.tready;
  validated_out_tvalid        <= fft_axis_out.tvalid; --axis_to_postbuf_tready.tready and tready_out_temp and fft_axis_out.tvalid;

packet_fifo_inst  : entity work.fifo_sync_1_0
  generic map(
    g_data_width             => c_out_data_width,
    g_pipe_width             => 1,
    g_size                   => 32,
    g_show_ahead             => false,
    g_almost_empty_threshold => 4,
    g_almost_full_threshold  => 16
  )
  port map(
    i_clk            => i_in_clk,
    i_reset          => i_in_reset,
    i_wr_data        => fft_axis_out.tdata,
    i_wren           => validated_out_tvalid,
    i_rden           => packet_rden,
    i_rd_pipe        => "0",
    o_rd_data        => packet_tdata,
    o_rddata_valid   => packet_tdata_valid,
    o_rd_pipe        => open,
    o_empty          => dfifo_empty,
    o_full           => open,
    o_almost_empty   => dfifo_almost_empty,
    o_almost_full    => dfifo_almost_full,
    o_count          => open,
    o_fifo_overflow  => open,
    o_fifo_underflow => open
  );


trailer_fifo_inst : entity work.fifo_sync_1_0
  generic map(
    g_data_width             => trailer_fifo_wdata'length,
    g_pipe_width             => 1,
    g_size                   => 32,
    g_show_ahead             => true,
    g_almost_empty_threshold => 12,
    g_almost_full_threshold  => 12
  )
  port map(
    i_clk            => i_in_clk,
    i_reset          => i_in_reset,
    i_wr_data        => trailer_fifo_wdata,
    i_wren           => trailer_fifo_write,
    i_rden           => trailer_fifo_read,
    i_rd_pipe        => "0",
    o_rd_data        => trailer_fifo_rdata,
    o_rddata_valid   => trailer_fifo_rvalid,
    o_rd_pipe        => open,
    o_empty          => open,
    o_full           => open,
    o_almost_empty   => open,
    o_almost_full    => open,
    o_count          => open,
    o_fifo_overflow  => open,
    o_fifo_underflow => open
  );

  

regen_packet_format_proc : process(i_in_clk)
begin
  if rising_edge(i_in_clk) then



    axis_to_postbuf.tvalid      <= '0';
    axis_to_postbuf.tstart      <= '0';
    axis_to_postbuf.tlast       <= '0';
    axis_to_postbuf.tkeep       <= (others => '1');
    axis_to_postbuf.tstrb       <= (others => '1');
    axis_to_postbuf.tid         <= (others => '0');
    axis_to_postbuf.tdest       <= (others => '0');
    trailer_fifo_read           <= '0';
    
    for idx in 0 to fft_overflow_in_clk'length-1 loop
      if fft_overflow_in_clk(idx)='1' then
        fft_overflow_latched_cur    <= '1';
      end if;
    end loop;--
    if fft_axis_out.tstart='1' and validated_out_tvalid='1' then
      -- we capture this when it comes out, and use it on the far side of the fifo.
      tuser_latch   <= fft_axis_out.tuser;
      tuser_latched <= '1';
    end if;
    
    
    if packet_tdata_valid='1' then
      axis_to_postbuf.tdata     <= packet_tdata;
      axis_to_postbuf.tvalid    <= '1';
    end if;
    if trailer_fifo_rvalid='1' then
      axis_to_postbuf.tvalid    <= '1';
      axis_to_postbuf.tstart    <= '0';
      axis_to_postbuf.tlast     <= '1';
      -- trailer
      -- 0 - FFTOverflow
      -- 1 - IFFTOverflow
      axis_to_postbuf.tdata     <= (others => '0');
      axis_to_postbuf.tdata(c_dbe_subg_footer_width-1 downto 0) <= trailer_fifo_rdata;
      if g_do_fft then
        axis_to_postbuf.tdata(c_dbe_subg_ftr_fft_mathoverflow)<= fft_overflow_latched_cur or or(fft_overflow_in_clk) or or(fft_overflow_latched_prev);
      else
        axis_to_postbuf.tdata(c_dbe_subg_ftr_ifft_mathoverflow)<= fft_overflow_latched_cur or or(fft_overflow_in_clk) or or(fft_overflow_latched_prev);
      end if;
      -- To ensure we mark the overflowing data, we mark the current packet, and the next two packets.
      
      fft_overflow_latched_prev(0) <= fft_overflow_latched_cur or or(fft_overflow_in_clk);
      fft_overflow_latched_prev(1) <= fft_overflow_latched_prev(0);
      fft_overflow_latched_cur <= '0';
      sample_loss_latched(sample_loss_latched'length-1 downto 1) <= sample_loss_latched(sample_loss_latched'length-2 downto 0); 
    end if;      

    case fifo_sm is
      when idle =>
        if tuser_latched='1' then
          fifo_sm     <= send_header;
        end if;
      when send_header =>
        axis_to_postbuf.tstart  <= '1';
        axis_to_postbuf.tvalid  <= '1';
        -- send the TUSER as the Packet header shifting bits to go back to "normal" format
        axis_to_postbuf.tdata   <= (others => '0');
        axis_to_postbuf.tdata(c_dbe_subg_hdr_epoch_msb downto c_dbe_subg_hdr_stream_number_lsb)   <= tuser_latch((c_dbe_subg_hdr_epoch_msb+96) downto 96);
        axis_to_postbuf.tdata(c_dbe_subg_hdr_sampnum_msb downto c_dbe_subg_hdr_sampnum_lsb)       <= tuser_latch(63 downto 0);
        -- bits 95 downto 64 are skipped as they are the scale schedule and we preserve only the version in the upper bits.
        axis_to_postbuf.tdata(c_dbe_subg_header_width-1 downto c_dbe_subg_hdr_fpga_chn_num_0_lsb) <= tuser_latch(fft_axis_out.tuser'length-1 downto (c_dbe_subg_hdr_epoch_msb+97));
        axis_to_postbuf.tuser   <= "0";
        tuser_latched           <= '0';
        fifo_sm                 <= wait_for_data;
        packet_count            <= 1;
      when wait_for_data =>
        if dfifo_almost_empty='0' then
          packet_rden           <= '1';
          fifo_sm               <= reading_fifo;
        end if;
      when reading_fifo =>
        packet_count            <= packet_count + 1;
        if dfifo_almost_empty='1' then
          fifo_sm               <= read_slowA;
          packet_rden           <= '0';
        end if;
        if packet_count=c_packet_size then
          fifo_sm               <= send_trailer;
          trailer_fifo_read     <= '1';
          packet_rden           <= '0';
        end if;
      when read_slowA =>
        if dfifo_almost_empty='0' then
          packet_rden           <= '1';
          fifo_sm               <= reading_fifo;
        else
          fifo_sm               <= read_slowB;
        end if;
      when read_slowB =>
        if dfifo_almost_empty='0' then
          packet_rden           <= '1';
          fifo_sm               <= reading_fifo;
        else
          fifo_sm               <= read_slowC;
        end if;
      when read_slowC =>
        if dfifo_empty='0' then
          packet_rden           <= '1';
          fifo_sm               <= reading_fifo;
        end if;
      when send_trailer => 
        if trailer_fifo_rvalid='1' then
          fifo_sm               <= idle;
        end if;
    end case;
    if sample_loss='1' then
      sample_loss_latched(0) <= '1';
    end if;
--    -- This flag can be used by the Scheduler block to fill in it's trailer.
--    -- It should give a live look at if the data overflowing.
    o_live_overflow_flag  <= fft_overflow_latched_cur or or(fft_overflow_latched_prev) or or(fft_overflow_in_clk);
    o_live_sample_lost    <= or(sample_loss_latched);
    if i_in_reset='1' then

      fft_overflow_latched_cur  <= '0';
      fft_overflow_latched_prev <= (others => '0');
      sample_loss_latched       <= (others => '0');
      packet_rden               <= '0';
      fifo_sm                   <= idle;
    end if;
  end if;
end process regen_packet_format_proc;


post_buffer : entity siriushdl.axis_buffer_1_0
generic map(
  g_data_buffsize           => 64,
  g_meta_buffsize           => 16,
  g_data_almost_full_thresh => 32,
  g_meta_almost_full_thresh => 8,
  g_axi_mode_input          => false,
  g_axi_mode_output         => True,
  g_tstart_exists           => true,
  g_packet_mode             => false,
  g_max_packet_size         => g_fft_size/g_wb_factor,
  g_use_meta_fifo           => false,
  g_use_tid                 => g_use_tid,
  g_use_tuser               => true,
  g_use_tdest               => g_use_tdest,
  g_async_fifo              => false
)
port map(
  i_axis_wclk               => i_in_clk,
  i_axis_wreset             => i_in_reset,
  i_w00_axis                => axis_to_postbuf,
  o_w00_axis                => axis_to_postbuf_tready, 
  o_meta_fifo_ovf           => oclk_error(c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_POSTBUF_META_FIFO_OVF_OFFSET), 
  o_data_fifo_ovf           => oclk_error(c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_POSTBUF_DATA_FIFO_OVF_OFFSET), 
  i_axis_cclk               => i_in_clk,
  i_axis_creset             => i_in_reset,
  o_c00_axis                => o_fft_axis_out,
  i_c00_axis                => i_fft_axis_out,
  o_out_fifo_ovf            => oclk_error(c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_POSTBUF_OUT_FIFO_OVF_OFFSET), 
  o_data_fifo_uf            => oclk_error(c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_POSTBUF_DATA_FIFO_UF_OFFSET), 
  o_meta_fifo_uf            => oclk_error(c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_POSTBUF_META_FIFO_UF_OFFSET),
  i_read_packet             => '1'
);

fft_error_inclk_cc_gen : for idx in 0 to inclk_error'length-1 generate
  signal err_reg    : std_logic;
  signal err_reg_d1 : std_logic;
begin
  buf_inclk_error : process (i_in_clk)
  begin
    if rising_edge(i_in_clk) then
      err_reg     <= inclk_error(idx);
      err_reg_d1  <= err_reg;
    end if;
  end process buf_inclk_error;

  inclk_buf_error_cc : entity work.cc_pulse_sync_1_0
    port map(
      i_clkA                 => i_in_clk,
      i_clkA_reset           => i_in_reset,
      i_input_pulse_clkA     => err_reg_d1,
      o_ready_for_pulse_clkA => open,
      o_pulse_ack_clkA       => open,
      i_clkB                 => i_aximm_clk,
      i_clkB_reset           => i_aximm_reset,
      o_output_pulse_clkB    => fft_errors(idx)
    );
end generate;

fft_error_oclk_cc_gen : for idx in c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_POSTBUF_META_FIFO_UF_OFFSET downto c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_FFT_OUT_FIFO_OVFB_OFFSET generate
  signal err_reg    : std_logic;
  signal err_reg_d1 : std_logic;
begin
  buf_oclk_error : process (i_in_clk)
  begin
    if rising_edge(i_in_clk) then
      err_reg     <= oclk_error(idx);
      err_reg_d1  <= err_reg;
    end if;
  end process buf_oclk_error;
  oclk_buf_error_cc : entity work.cc_pulse_sync_1_0
    port map(
      i_clkA                 => i_in_clk,
      i_clkA_reset           => i_in_reset,
      i_input_pulse_clkA     => err_reg_d1,
      o_ready_for_pulse_clkA => open,
      o_pulse_ack_clkA       => open,
      i_clkB                 => i_aximm_clk,
      i_clkB_reset           => i_aximm_reset,
      o_output_pulse_clkB    => fft_errors(idx)
    );
end generate;

fft_ov_cc_gen : for idx in 0 to fft_overflow_in_clk'length-1 generate
  signal overflow_temp  : std_logic;
  signal overflow_temp_d1 : std_logic;
  signal overflow_in_temp_d1 : std_logic;
  signal overflow_in_temp_d2 : std_logic;
  signal cc_ready       : std_logic; 
begin
  prep_error_proc : process (i_in_clk)
  begin
    if rising_edge(i_in_clk) then
      overflow_in_temp_d1         <= fft_overflow_in_clk(idx);
      overflow_in_temp_d2         <= overflow_in_temp_d1;
      if cc_ready='1' then 
        overflow_temp             <= overflow_in_temp_d2;
      else
        overflow_temp             <= '0';
      end if;
      overflow_temp_d1            <= overflow_temp;
    end if;
  end process prep_error_proc;


  --overflow_temp <= fft_overflow_in_clk(idx) when cc_ready='1' else '0'; -- we might miss some overflows, but we won't error and should catch the first overflow.
  fft_ov_cc : entity work.cc_pulse_sync_1_0
    port map(
      i_clkA                 => i_in_clk,
      i_clkA_reset           => i_in_reset,
      i_input_pulse_clkA     => overflow_temp_d1,
      o_ready_for_pulse_clkA => cc_ready,
      o_pulse_ack_clkA       => open,
      i_clkB                 => i_aximm_clk,
      i_clkB_reset           => i_aximm_reset,
      o_output_pulse_clkB    => o_fft_overflow_aximm(idx)
    );
end generate;





end architecture math_casper_wb_fft_dbe_axi_2_0_arch;