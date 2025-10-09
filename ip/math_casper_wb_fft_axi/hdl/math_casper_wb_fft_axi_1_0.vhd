--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:   math_casper_wb_fft_axi_1_0
-- Created by: Matthew Schiller
-- Created on: December 5, 2023
-- Description: Wraps the Casper WB FFT as an AXI streaming block
-- Provides the following functions:
-- 1) Timestamp forwarding (via meta fifo)
-- 2) Sync signal emulation to provide sync (at reset or on AXI size error)
-- 3) AXI frame size verification
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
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

entity math_casper_wb_fft_axi_1_0 is
  Generic
  (
    g_do_fft                    : boolean := true;  --set to false to execute an IFFT
    g_do_dif                    : boolean := true;  --WHen True = do Decimation in Frequency, when False = Do Decimation in Time.
    g_input_has_tstart          : boolean := false;
    g_bitrevoutput              : boolean := true;  -- set to true to apply bit-revorder on output
    g_use_fftshift              : boolean := false; -- when true outputs will be equivalent to matlab fftshift(fft())
    g_use_seperate              : boolean := false;
    g_input_msb_order           : boolean := true;  -- When true inputs are S0S1S2S3 packed (eg oldest samples is highest bits), when false inputs are S3S2S1S0 packed (latest sample is in highest bit)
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
    -- Input TUSER definition
    -- TUser 63:00 = Timestamp
    -- Tuser 95:64 = Scale Schedule (gain inside FFT)
    -- Tuser >=96  = User generated (will be captured at the start of the packet)
    i_fft_axis_in               : in t_axi_s_c_to_w;  -- axis worker in from the controller block
    o_fft_axis_in               : out t_axi_s_w_to_c; -- Tready out to the controller block
    
    -- Errors on i_in_clk
    o_meta_fifo_overflow        : out std_logic;
    o_meta_fifo_underflow       : out std_logic;
    o_fft_input_size_unexpected : out std_logic;
    o_ovflw                     : out std_logic_vector(31 downto 0) := (others => '0');
    o_meta_fifo_ovf             : out std_logic;  -- Meta fifo overflow flag  on i_in_clk
    o_data_fifo_ovf             : out std_logic;  -- Data fifo overflow flag  on i_in_clk

    i_out_clk                   : in std_logic;
    i_out_reset                 : in std_logic;

    -- Output TUSER definition
    -- TUser 63:00 = Timestamp
    -- Tuser 95:64 = FFT Cell Count
    -- Tuser >=96 = User generated (will be captured at the start of the packet) 
    o_fft_axis_out              : out t_axi_s_c_to_w;
    i_fft_axis_out              : in t_axi_s_w_to_c;


    -- Errors on i_out_clk
    o_out_fifo_ovf              : out std_logic;   -- Out fifo overflow flag  on i_out_clk
    o_data_fifo_uf              : out std_logic;   -- Data fifo underflow on i_out_clk
    o_meta_fifo_uf              : out std_logic   -- Meta fifo underflow on i_out_clk



  );
end math_casper_wb_fft_axi_1_0;

architecture math_casper_wb_fft_axi_1_0_arch of math_casper_wb_fft_axi_1_0 is
constant c_in_data_width                : integer := g_input_width*2*g_wb_factor;
constant c_in_tstrb_tkeep_length        : integer := integer(ceil(real(c_in_data_width)/8.0)); -- this might not be correct if c_data_length isn't a multiple of 8... think before changing c_data_length....
-- We override the default constant and convert to Generics for all control lines we use.
constant c_fft_mode                     : t_fft :=  
                                                (
                                                  use_reorder         => g_bitrevoutput, 
                                                  use_fft_shift       => g_use_fftshift, 
                                                  use_separate        => g_use_seperate,  -- we'll actually use seperate on ngVLA but let's start with complex  -- @suppress "VHDL code line exceeds 120 characters. Long lines badly affect code readability"
                                                  nof_chan            => 0, 
                                                  wb_factor           => g_wb_factor, 
                                                  nof_points          => g_fft_size, 
                                                  in_dat_w            => 18, 
                                                  out_dat_w           => g_output_width, 
                                                  out_gain_w          => 0, 
                                                  stage_dat_w         => g_stage_dat_w, 
                                                  twiddle_dat_w       => g_twiddle_width, 
                                                  max_addr_w          => c_max_addr_w,
                                                  guard_w             => g_guard_w,
                                                  guard_enable        => (g_guard_w>0),
                                                  stat_data_w         => 56,
                                                  stat_data_sz        => 2,
                                                  pipe_reo_in_place   => false
                                                );
constant c_fft_pipeline_dsp             : t_fft_pipeline := (2, 4, 5, 2, 1, 0, 1);

signal in_data_axis                     : t_axi_s_c_to_w(tdata(c_in_data_width-1 downto 0),tstrb(c_in_tstrb_tkeep_length-1 downto 0),tkeep(c_in_tstrb_tkeep_length-1 downto 0),tid(i_fft_axis_in.tid'length-1 downto 0),tuser(i_fft_axis_in.tuser'length-1 downto 0),tdest(i_fft_axis_in.tdest'length-1 downto 0));

signal in_data_axis_tr                  : t_axi_s_w_to_c;
signal in_data_axis_p                   : t_axi_s_c_to_w(tdata(c_in_data_width-1 downto 0),tstrb(c_in_tstrb_tkeep_length-1 downto 0),tkeep(c_in_tstrb_tkeep_length-1 downto 0),tid(i_fft_axis_in.tid'length-1 downto 0),tuser(i_fft_axis_in.tuser'length-1 downto 0),tdest(i_fft_axis_in.tdest'length-1 downto 0));
--constant c_round_mode                   : t_rounding_mode := ROUND;
signal tready                           : std_logic;
signal in_data_valid                    : std_logic;


signal wb_fft_in_val                    : std_logic;
signal wb_fft_in_sync                   : std_logic;
signal wb_fft_in_re_arr                 : t_slv_44_arr(g_wb_factor-1 downto 0); 
signal wb_fft_in_im_arr                 : t_slv_44_arr(g_wb_factor-1 downto 0); 

signal wb_fft_shiftreg                  : std_logic_vector(31  DOWNTO 0); --! Shift register
signal input_cell_count                 : integer range 0 to g_fft_size;
signal wait_for_data                    : std_logic;
signal tuser_cap                        : std_logic_vector(i_fft_axis_in.tuser'length-1 downto 0) := (others => '0');
signal tid_cap                          : std_logic_vector(i_fft_axis_in.tid'length-1 downto 0) := (others => '0');
signal tdest_cap                        : std_logic_vector(i_fft_axis_in.tdest'length-1 downto 0) := (others => '0');
signal meta_data_fifo_wren              : std_logic;
constant c_meta_fifo_width              : integer := i_fft_axis_in.tuser'length + i_fft_axis_in.tid'length + i_fft_axis_in.tdest'length;

signal meta_data_fifo_wrdata            : std_logic_vector(c_meta_fifo_width-1 downto 0);
signal meta_data_fifo_wrdata_d1         : std_logic_vector(c_meta_fifo_width-1 downto 0);
signal meta_data_fifo_wrdata_d2         : std_logic_vector(c_meta_fifo_width-1 downto 0);
signal meta_data_fifo_wren_d1           : std_logic;
signal meta_data_fifo_wren_d2           : std_logic;
signal meta_data_fifo_rddata            : std_logic_vector(c_meta_fifo_width-1 downto 0);
signal meta_data_fifo_rden              : std_logic;
signal meta_data_fifo_rddata_valid      : std_logic;
--signal meta_data_fifo_empty             : std_logic;

signal meta_almost_full                 : std_logic;

signal force_sync                       : std_logic;



signal wb_fft_out_val                   : std_logic;
signal wb_fft_out_sync                  : std_logic;
signal wb_fft_out_re_arr                : t_slv_64_arr(g_wb_factor-1 downto 0); 
signal wb_fft_out_im_arr                : t_slv_64_arr(g_wb_factor-1 downto 0); 

signal tready_from_axis_buffer          : t_axi_s_w_to_c;
constant c_out_data_width               : integer := g_output_width*2*g_wb_factor;
constant c_out_tstrb_tkeep_length       : integer := integer(ceil(real(c_out_data_width)/8.0)); -- this might not be correct if c_data_length isn't a multiple of 8... think before changing c_data_length....


signal data_to_axis_buffer              : t_axi_s_c_to_w(tdata(c_out_data_width-1 downto 0),tstrb(c_out_tstrb_tkeep_length-1 downto 0),tkeep(c_out_tstrb_tkeep_length-1 downto 0),tid(i_fft_axis_in.tid'length-1 downto 0),tuser(i_fft_axis_in.tuser'length-1 downto 0),tdest(i_fft_axis_in.tdest'length-1 downto 0));


signal fft_out_cnt                      : unsigned(f_log2_ceil(g_fft_size) downto 0);
signal packet_start                     : std_logic;
signal packet_end                       : std_logic;
signal packet_data                      : std_logic_vector(c_out_data_width-1 downto 0);
signal packet_data_valid                : std_logic;
signal meta_rd_pipe_in                  : std_logic_vector(c_out_data_width+1 downto 0);
signal meta_rd_pipe_out                 : std_logic_vector(c_out_data_width+1 downto 0);
signal meta_reset                       : std_logic;
signal wb_fft_shiftreg_to_fft           : std_logic_vector(31 DOWNTO 0);
signal wb_fft_in_sync_to_fft            : std_logic;
signal wb_fft_in_re_arr_to_fft          : t_slv_44_arr(g_wb_factor-1 downto 0);
signal wb_fft_in_im_arr_to_fft          : t_slv_44_arr(g_wb_factor-1 downto 0);
signal wb_fft_in_val_to_fft             : std_logic;
--signal meta_reseth                      : std_logic;
begin

-- the Casper block does not support DIT or IFFT yet, we need to add those...
assert g_do_dif report "Casper FFT does not yet support DIT mode" severity failure;
--assert g_do_fft report "Casper FFT does not yet support IFFT mode" severity failure;
assert g_fft_cell_to_capture_ts < g_fft_size report "Timestamp Capture point must be in FFTsize" severity failure;
-- Insert a Tstart if tstart isn't already present
tstart_gen : if g_input_has_tstart generate
  o_fft_axis_in <= in_data_axis_tr;
  in_data_axis_p  <= i_fft_axis_in;
else generate
  axis_start_inst : entity siriushdl.axis_start_packet_generator_1_0
    generic map(
      g_mask_until_tlast  => false  -- the first packet will be assumed to be synchronized, but the logic below should catch if it is not.
    )
    port map(
      i_axis_clk          => i_in_clk,
      i_axis_reset        => i_in_reset,
      i_w00_axis          => i_fft_axis_in,
      o_w00_axis          => o_fft_axis_in,
      o_c00_axis          => in_data_axis_p,
      i_c00_axis          => in_data_axis_tr
    );
end generate tstart_gen;

in_data_axis_tr.tready  <= tready;

tready                  <= (not(wb_fft_in_sync) and not(wait_for_data) and not(meta_almost_full)) and tready_from_axis_buffer.tready; -- we are not ready if we are syncing.
in_data_axis                              <= in_data_axis_p;
in_data_valid                             <= in_data_axis_p.tvalid and tready;

wb_fft_input_interface_proc : process(i_in_clk)
variable temp_dword : std_logic_vector((g_input_width*2)-1 downto 0);
begin
  if rising_edge(i_in_clk) then

    wb_fft_in_val                             <= in_data_valid;
    wb_fft_in_sync                            <= '0';
    meta_data_fifo_wren                       <= '0';
    o_fft_input_size_unexpected               <= '0';
    if in_data_valid='1' then
      input_cell_count                        <= input_cell_count + 1;
      if g_input_msb_order then
        -- S0 is in highest bits of axi data
        for idx in 0 to (g_wb_factor-1) loop
          temp_dword                          := in_data_axis.tdata(((temp_dword'length)*(idx+1))-1 downto (temp_dword'length)*(idx));
          wb_fft_in_re_arr(g_wb_factor-idx-1) <= std_logic_vector(resize(signed(temp_dword(g_input_width*2-1 downto g_input_width)),44));
          wb_fft_in_im_arr(g_wb_factor-idx-1) <= std_logic_vector(resize(signed(temp_dword(g_input_width-1 downto 0)),44));
        end loop;
      else
        for idx in 0 to (g_wb_factor-1) loop
          temp_dword                          := in_data_axis.tdata(((temp_dword'length)*(idx+1))-1 downto (temp_dword'length)*(idx));
          wb_fft_in_re_arr(idx)               <= std_logic_vector(resize(signed(temp_dword(g_input_width*2-1 downto g_input_width)),44));
          wb_fft_in_im_arr(idx)               <= std_logic_vector(resize(signed(temp_dword(g_input_width-1 downto 0)),44));
        end loop;      
      end if;
      if input_cell_count=g_fft_cell_to_capture_ts then
        tuser_cap(63 downto 0)                <= in_data_axis.tuser(63 downto 0);
      end if;
    end if;
    
    if in_data_axis.tlast='1' and in_data_valid='1' then
      -- last data word according to AXI.
      if input_cell_count=((g_fft_size/g_wb_factor)-1) then
        input_cell_count                          <= 0;
        meta_data_fifo_wrdata                     <= tuser_cap & tid_cap & tdest_cap;
        meta_data_fifo_wren                       <= '1';
      else
        o_fft_input_size_unexpected               <= '1';
        force_sync                                <= '1'; -- force a sync on the next start.
        -- This is bad, the FFTsize didn't match set the error bit, and let resyncing happen on the next cycle
      end if;
    end if;
    if in_data_axis.tstart='1' and in_data_valid='1' then
      if g_use_tuser and i_fft_axis_in.tuser'length>96 then
        tuser_cap(tuser_cap'length-1 downto 96)   <= in_data_axis.tuser(in_data_axis.tuser'length-1 downto 96);
      end if;
      wb_fft_shiftreg                             <= in_data_axis.tuser(95 downto 64);
      tid_cap                                     <= in_data_axis.tid;
      tdest_cap                                   <= in_data_axis.tdest;
      if g_fft_cell_to_capture_ts=0 then
        tuser_cap(63 downto 0)                    <= in_data_axis.tuser(63 downto 0);
      end if;
      if input_cell_count/=0 or force_sync='1' then -- we should be at zero, if we aren't, that'a problem.  THat could happen if either the last Tlast was wrong
        wb_fft_in_sync      <= '1';
        wb_fft_in_val       <= '1';
        input_cell_count    <= 1; -- advance the input_Cell_count to 1, but we still need to actually process this data..
        wait_for_data       <= '1'; -- we'll have to process the first cell eventually and need to hold longer than the sync
        force_sync          <= '0';
      end if;
    end if;
    if wait_for_data='1' and wb_fft_in_sync='1' then
      wb_fft_in_sync        <= '0';
      wb_fft_in_val         <= '1'; -- send the data for the first cell into the fft.
    end if;
    if wait_for_data='1' and wb_fft_in_sync='0' then
      wait_for_data         <= '0'; -- allow data to flow normally after a sync.
    end if;
    meta_data_fifo_wrdata_d1 <= meta_data_fifo_wrdata;
    meta_data_fifo_wrdata_d2 <= meta_data_fifo_wrdata_d1;
    meta_data_fifo_wren_d1   <= meta_data_fifo_wren;
    meta_data_fifo_wren_d2   <= meta_data_fifo_wren_d1;
    if i_in_reset='1' then
      wb_fft_in_val         <= '1'; -- always enabled in reset to allow syncing in reset
      wb_fft_in_sync        <= '1'; -- always syncing in reset
      wb_fft_in_re_arr      <= (others => (others => '0'));
      wb_fft_in_im_arr      <= (others => (others => '0'));
      wait_for_data         <= '0';
      input_cell_count      <= 0;
      force_sync            <= '0';
		--tuser_cap				 <= (others => '0');
    end if;
  end if;
end process wb_fft_input_interface_proc;

reg_fft_sigs_proc : process (i_in_clk)
begin
  if rising_edge(i_in_clk) then
    -- When we aren't in FFTshift mode (and IFFT)
    wb_fft_shiftreg_to_fft  <= wb_fft_shiftreg;
    wb_fft_in_sync_to_fft   <= wb_fft_in_sync;
    wb_fft_in_re_arr_to_fft <= wb_fft_in_re_arr;
    wb_fft_in_im_arr_to_fft <= wb_fft_in_im_arr;
    wb_fft_in_val_to_fft    <= wb_fft_in_val;
  end if;
end process reg_fft_sigs_proc;

wb_fft_inst : entity wb_fft_lib.fft_r2_wide
  generic map(
    g_fft             => c_fft_mode,
    g_do_ifft         => not(g_do_fft),
    g_pft_pipeline    => c_fft_pipeline_dsp,
    g_fft_pipeline    => c_fft_pipeline_dsp,
    g_alt_output      => true,
    g_use_variant     => "4DSP",
    g_use_dsp         => "yes",
    g_ovflw_behav     => g_ovflw_behav,
    g_round           => stringround_to_enum_round(g_use_round),
    g_use_mult_round  => stringround_to_enum_round(g_use_mult_round),
    g_ram_primitive   => "auto",
    g_twid_file_stem  => "UNUSED"
  )
  port map(
    clken             => '1',
    clk               => i_in_clk,
    in_sync           => wb_fft_in_sync_to_fft,
    shiftreg          => wb_fft_shiftreg_to_fft(ceil_log2(c_fft_mode.nof_points)-1 DOWNTO 0),
    in_re_arr         => wb_fft_in_re_arr_to_fft,
    in_im_arr         => wb_fft_in_im_arr_to_fft,
    in_val            => wb_fft_in_val_to_fft,
    out_re_arr        => wb_fft_out_re_arr,
    out_im_arr        => wb_fft_out_im_arr,
    ovflw             => o_ovflw(ceil_log2(c_fft_mode.nof_points)-1 downto 0),
    out_sync          => wb_fft_out_sync,
    out_val           => wb_fft_out_val
  );

-- On the output of the wb_Fft we need to mask out any sample that has sync='1' and val='1'
-- However that will initialize our counters to help us packetize the output data
-- a packet start is either the first sample after sync='1' and val='1' or the place where the counters are 0.
-- We will have a pipe delay on the wb_out data such that we can read the meta fifo at the start of a packet
-- This read of the meta fifo will allow us to properly timestamp the output data.
 
output_message_proc : process (i_in_clk)
variable temp_dword : std_logic_vector((g_output_width*2)-1 downto 0);
begin
  if rising_edge(i_in_clk) then
    packet_start        <= '0';
    packet_end          <= '0';
    packet_data_valid   <= '0';
    if wb_fft_out_sync='1' and wb_fft_out_val='1' and fft_out_cnt>0 then
      -- this should happen at startup (after reset), but also anytime we think we are out of sync
      fft_out_cnt       <= to_unsigned(0, fft_out_cnt'length);
      -- send 1 word to "end" the packet, we realize that if resync happens things are going to be broken, but we don't want the first "fixed" packet to be too long.
      -- note when this happens the meta fifo will be in reset, so a read won't actually occur.
      packet_data_valid <= '1';
      packet_end        <= '1';
      --meta_reseth       <= '1'; -- we hold reset until we know the current packet is "done" processing, given that the casper FFT block has significant latency when syncing, we shouldn't get valid data for quite some time allowing time for this during syncs.
    end if;
    if meta_rd_pipe_out(meta_rd_pipe_out'length-1)='1' and meta_rd_pipe_out(meta_rd_pipe_out'length-2)='1' then
      --meta_reseth       <= '0'; -- reset complete
    end if;
    if wb_fft_out_sync='0' and wb_fft_out_val='1' then
      -- it's valid data and not syncing
      if fft_out_cnt=((g_fft_size/g_wb_factor)-1) then
        packet_end      <= '1';
        fft_out_cnt     <= to_unsigned(0, fft_out_cnt'length);
      else
        fft_out_cnt     <= fft_out_cnt + 1;
      end if;
      if fft_out_cnt=0 then
        packet_start    <= '1';
      end if;
      packet_data_valid <= '1';
    end if;

    if g_output_msb_order then
      for idx in 0 to (g_wb_factor-1) loop
        temp_dword                          := wb_fft_out_re_arr(g_wb_factor-idx-1)(g_output_width-1 downto 0) & wb_fft_out_im_arr(g_wb_factor-idx-1)(g_output_width-1 downto 0); 
        packet_data(((temp_dword'length)*(idx+1))-1 downto (temp_dword'length)*(idx)) <= temp_dword;
      end loop;
    else
      for idx in 0 to (g_wb_factor-1) loop
        temp_dword                          := wb_fft_out_re_arr(idx)(g_output_width-1 downto 0) & wb_fft_out_im_arr(idx)(g_output_width-1 downto 0); 
        packet_data(((temp_dword'length)*(idx+1))-1 downto (temp_dword'length)*(idx)) <= temp_dword;
      end loop;
    end if;
    if i_in_reset='1' then
      fft_out_cnt   <= to_unsigned(0, fft_out_cnt'length);
      --meta_reseth   <= '0'; -- we'll only hold reset based on the sync signal for this case, but that should happen since sync='1' during reset.
    end if;
  end if;
end process output_message_proc;

meta_reset <= wb_fft_in_sync;

meta_rd_pipe_in     <= packet_end & packet_data_valid & packet_data;
meta_data_fifo_rden <= packet_start;

meta_fifo_inst : entity work.fifo_sync_1_0
  generic map(
    g_data_width             => c_meta_fifo_width,
    g_pipe_width             => meta_rd_pipe_in'length,
    g_size                   => g_meta_fifo_depth,
    g_show_ahead             => false,
    g_almost_empty_threshold => 1,
    g_almost_full_threshold  => g_meta_fifo_depth-2
  )
  port map(
    i_clk            => i_in_clk,
    i_reset          => meta_reset, -- force a reset when we are syncing
    i_wr_data        => meta_data_fifo_wrdata_d2,
    i_wren           => meta_data_fifo_wren_d2,
    i_rden           => meta_data_fifo_rden,
    i_rd_pipe        => meta_rd_pipe_in,
    o_rd_data        => meta_data_fifo_rddata,
    o_rddata_valid   => meta_data_fifo_rddata_valid,
    o_rd_pipe        => meta_rd_pipe_out,
    o_empty          => open,
    o_full           => open,
    o_almost_empty   => open,
    o_almost_full    => meta_almost_full,
    o_count          => open,
    o_fifo_overflow  => o_meta_fifo_overflow,
    o_fifo_underflow => o_meta_fifo_underflow
  );
-- meta_data_fifo_wrdata                     <= tuser_cap & tid_cap & tdest_cap;
data_to_axis_buffer.tdata   <= meta_rd_pipe_out(c_out_data_width-1 downto 0);
data_to_axis_buffer.tstart  <= meta_data_fifo_rddata_valid;
data_to_axis_buffer.tlast   <= meta_rd_pipe_out(c_out_data_width+1);
data_to_axis_buffer.tvalid  <= meta_rd_pipe_out(c_out_data_width);
data_to_axis_buffer.tdest   <= meta_data_fifo_rddata(data_to_axis_buffer.tdest'length-1 downto 0);
data_to_axis_buffer.tid     <= meta_data_fifo_rddata(data_to_axis_buffer.tdest'length+data_to_axis_buffer.tid'length-1 downto data_to_axis_buffer.tdest'length);
data_to_axis_buffer.tuser   <= meta_data_fifo_rddata(meta_data_fifo_rddata'length-1 downto data_to_axis_buffer.tdest'length+data_to_axis_buffer.tid'length);
data_to_axis_buffer.tkeep   <= (others => '1');
data_to_axis_buffer.tstrb   <= (others => '1');

fft_axi_buf : entity siriushdl.axis_buffer_1_0
  generic map(
    g_data_buffsize           => g_data_buffsize,
    g_meta_buffsize           => 32,
    g_data_almost_full_thresh => g_data_almost_full_thresh,
    g_meta_almost_full_thresh => 8,
    g_axi_mode_input          => false,
    g_axi_mode_output         => true,
    g_tstart_exists           => true,
    g_packet_mode             => false,
    g_max_packet_size         => g_fft_size,
    g_use_meta_fifo           => true,
    g_use_tid                 => g_use_tid,
    g_use_tuser               => g_use_tuser,
    g_use_tdest               => g_use_tdest,
    g_async_fifo              => g_async_fifo
  )
  port map(
    i_axis_wclk               => i_in_clk,
    i_axis_wreset             => i_in_reset,
    i_w00_axis                => data_to_axis_buffer,
    o_w00_axis                => tready_from_axis_buffer,
    o_meta_fifo_ovf           => o_meta_fifo_ovf,
    o_data_fifo_ovf           => o_data_fifo_ovf,
    i_axis_cclk               => i_out_clk,
    i_axis_creset             => i_out_reset,
    o_c00_axis                => o_fft_axis_out,
    i_c00_axis                => i_fft_axis_out,
    o_out_fifo_ovf            => o_out_fifo_ovf,
    o_data_fifo_uf            => o_data_fifo_uf,
    o_meta_fifo_uf            => o_meta_fifo_uf,
    i_read_packet             => '1'
  );

end architecture math_casper_wb_fft_axi_1_0_arch;