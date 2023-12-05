--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:   x_casper_wb_fft_axi_1_0
-- Created by: Matthew Schiller
-- Created on: December 5, 2023
-- Description: Wraps the Casper WB FFT as an AXI streaming block
-- Provides the following functions:
-- 1) Timestamp forwarding (via meta fifo)
-- 2) Sync signal emulation to provide sync (at reset or on AXI size error)
-- 3) AXI frame size verification
--------------------------------------------------------------------------------
-- Copyright NRAO 12/5/2023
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

entity x_casper_wb_fft_axi_1_0 is
  Generic
  (
    g_do_fft                    : boolean := true;  --set to false to execute an IFFT
    g_do_dif                    : boolean := true;  --WHen True = do Decimation in Frequency, when False = Do Decimation in Time.
    g_input_has_tstart          : boolean := false;
    g_bitrevoutput              : boolean := true;  -- set to true to apply bit-revorder on output
    g_use_fftshift              : boolean := false; -- when true outputs will be equivalent to matlab fftshift(fft())
    g_use_seperate              : boolean := false;
    g_input_msb_order           : boolean := true;  -- When true inputs are S0S1S2S3 packed (eg oldest samples is highest bits), when false inputs Sar S3S2S1S0 packed (latest sample is in highest bit)
    g_wb_factor                 : integer := 16;    -- how many samples arrive in parallel
    g_fft_size                  : integer := 8192;
    g_input_width               : integer := 12;
    g_output_width              : integer := 18;
    
    g_use_tid                   : boolean := false;
    g_use_tdest                 : boolean := false;
    g_use_tuser                 : boolean := true; -- The Timestamp is usually contained on Tuser, if this is off, no input Tuser data will be forwarded

    g_fft_cell_to_capture_ts    : natural -- We capture the TS of TUser on a specific sample, to allow the timestamp to be free-flowing on the input
                                           -- for an overlap/save fft this is critical because we have to match the timestamp captured to the timestamp after overlap removal
    
  );
  Port
  (
    i_clk                       : in std_logic;
    i_reset                     : in std_logic;
    -- Input TUSER definition
    -- TUser 63:00 = Timestamp
    -- Tuser 95:64 = Unused, and ignored!
    -- Tuser >=96  = User generated (will be captured at the start of the packet)
    i_fft_axis_in               : in t_axi_s_c_to_w;  -- axis worker in from the controller block
    o_fft_axis_in               : out t_axi_s_w_to_c; -- Tready out to the controller block
    -- Input samples are assumed to be packed MSB first
    -- A0 A1 A2 A3 A4 A5 A6

    -- Output TUSER definition
    -- TUser 63:00 = Timestamp
    -- Tuser 95:64 = FFT Cell Count
    -- Tuser >=96 = User generated (will be captured at the start of the packet) 
    o_fft_axis_out              : out t_axi_s_c_to_w;
    i_fft_axis_out              : in t_axi_s_c_to_w;


    -- Errors
    o_fft_input_size_unexpected : out std_logic;
    o_ovflw                     : out std_logic_vector(15 downto 0) := (others => '0')

  );
end x_casper_wb_fft_axi_1_0;

architecture x_casper_wb_fft_axi_1_0_arch of x_casper_wb_fft_axi_1_0 is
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
                                                  in_dat_w            => g_input_width, 
                                                  out_dat_w           => g_output_width, 
                                                  out_gain_w          => 0, 
                                                  stage_dat_w         => 18, 
                                                  twiddle_dat_w       => 18, 
                                                  max_addr_w          => c_max_addr_w,
                                                  guard_w             => 0,
                                                  guard_enable        => false,
                                                  stat_data_w         => 56,
                                                  stat_data_sz        => 2,
                                                  pipe_reo_in_place   => false
                                                );

signal in_data_axis                     : t_axi_s_c_to_w(tdata(c_in_data_width-1 downto 0),tstrb(c_in_tstrb_tkeep_length-1 downto 0),tkeep(c_in_tstrb_tkeep_length-1 downto 0),tid(i_fft_axis_in.tid'length-1 downto 0),tuser(i_fft_axis_in.tuser'length-1 downto 0),tdest(i_fft_axis_in.tdest'length-1 downto 0));
signal in_data_axis_tr                  : t_axi_s_w_to_c;
signal c_round_mode                     : t_rounding_mode := ROUND;
signal tready                           : std_logic;
signal in_data_valid                    : std_logic;


signal wb_fft_in_val                    : std_logic;
signal wb_fft_in_sync                   : std_logic;
signal wb_fft_in_re_arr                 : t_slv_44_arr(g_wb_factor-1 downto 0); 
signal wb_fft_in_im_arr                 : t_slv_44_arr(g_wb_factor-1 downto 0); 
signal wb_fft_out_val                   : std_logic;
signal wb_fft_out_sync                  : std_logic;
signal wb_fft_out_re_arr                : t_slv_64_arr(g_wb_factor-1 downto 0); 
signal wb_fft_out_im_arr                : t_slv_64_arr(g_wb_factor-1 downto 0); 
signal wb_fft_shiftreg                  : std_logic_vector(15  DOWNTO 0); --! Shift register
signal input_cell_count                 : integer range 0 to g_fft_size;
signal wait_for_data                    : std_logic;
signal tuser_cap                        : std_logic_vector(i_fft_axis_in.tuser'length-1 downto 0);
signal tid_cap                          : std_logic_vector(i_fft_axis_in.tid'length-1 downto 0);
signal tdest_cap                        : std_logic_vector(i_fft_axis_in.tdest'length-1 downto 0);
begin

-- the Casper block does not support DIT or IFFT yet, we need to add those...
assert g_do_dif report "Casper FFT does not yet support DIT mode" severity failure;
assert g_do_fft report "Casper FFT does not yet support IFFT mode" severity failure;
assert g_fft_size<=65536 report "As of 1.0 the x_casper_wb_fft_axi wrapper does not support more than 64K fft/ifft" severity failure;
assert g_fft_cell_to_capture_ts < g_fft_size report "Timestamp Capture point must be in FFTsize" severity failure;
-- Insert a Tstart if tstart isn't already present
tstart_gen : if g_input_has_tstart generate
  o_fft_axis_in <= in_data_axis_tr;
  in_data_axis  <= i_fft_axis_in;
else generate
  axis_start_inst : entity siriushdl.axis_start_packet_generator_1_0
    generic map(
      g_mask_until_tlast  => false  -- the first packet will be assumed to be synchronized, but the logic below should catch if it is not.
    )
    port map(
      i_axis_clk          => i_clk,
      i_axis_reset        => i_reset,
      i_w00_axis          => i_fft_axis_in,
      o_w00_axis          => o_fft_axis_in,
      o_c00_axis          => in_data_axis,
      i_c00_axis          => in_data_axis_tr
    );
end generate tstart_gen;

in_data_axis_tr.tready  <= tready;
in_data_valid           <= in_data_axis.tvalid and tready='1';
tready                  <= not(wb_fft_in_sync) and not(wait_for_data); -- we are not ready if we are syncing.

wb_fft_input_interface_proc : process(i_clk)
variable temp_dword : std_logic_vector((g_input_width*2)-1 downto 0);
begin
  if rising_edge(i_clk) then
    wb_fft_in_val                             <= '0';
    wb_fft_in_sync                            <= '0';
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
      if input_cell_count=(g_fft_size-1) then
        input_cell_count                          <= 0;
      else
        o_fft_input_size_unexpected               <= '1';
        -- This is bad, the FFTsize didn't match set the error bit, and let resyncing happen on the next cycle
      end if;
    if in_data_axis.tstart='1' and in_data_valid='1' then
      if g_use_tuser and i_fft_axis_in.tuser'length>96 then
        tuser_cap(tuser_cap'length-1 downto 96)   <= in_data_axis.tuser(in_data_axis.tuser'length-1 downto 96);
      end if;
      tid_cap                                     <= in_data_axis.tid;
      tdest_cap                                   <= in_data_axis.tdest;
      if g_fft_cell_to_capture_ts=0 then
        tuser_cap(63 downto 0)                    <= in_data_axis.tuser(63 downto 0);
      end if;
      if input_cell_count/=0 then
        wb_fft_in_sync      <= '1';
        wb_fft_in_val       <= '1';
        input_cell_count    <= 1; -- advance the input_Cell_count to 1, but we still need to actually process this data..
        wait_for_data       <= '1'; -- we'll have to process the first cell eventually and need to hold longer than the sync
      end if;
    end if;
    if wait_for_data='1' and wb_fft_in_sync='1' then
      wb_fft_in_sync        <= '0';
      wb_fft_in_val         <= '1'; -- send the data for the first cell into the fft.
    end if;
    if wait_for_data='1' and wb_fft_in_sync='0' then
      wait_for_data         <= '0';
      
    end if;
    



    if i_reset='1' then
      wb_fft_in_val         <= '1'; -- always enabled in reset to allow syncing in reset
      wb_fft_in_sync        <= '1'; -- always syncing in reset
      wb_fft_in_re_arr      <= (others => (others => '0'));
      wb_fft_in_im_arr      <= (others => (others => '0'));
      wait_for_data         <= '0';
      input_cell_count      <= 0;
    end if;
  end if;
end process wb_fft_input_interface_proc;



wb_fft_inst : entity wb_fft_lib.fft_r2_wide
  generic map(
    g_fft             => c_fft_mode,
    g_pft_pipeline    => c_fft_pipeline,
    g_fft_pipeline    => c_fft_pipeline,
    g_alt_output      => true,
    g_use_variant     => "4DSP",
    g_use_dsp         => "yes",
    g_ovflw_behav     => "SATURATE",
    g_round           => c_round_mode,
    g_use_mult_round  => c_round_mode,
    g_ram_primitive   => "auto",
    g_twid_file_stem  => "UNUSED"
  )
  port map(
    clken             => '1',
    clk               => i_clk,
    in_sync           => wb_fft_in_sync,
    shiftreg          => wb_fft_shiftreg(ceil_log2(c_fft_mode.nof_points)-1 DOWNTO 0),
    in_re_arr         => wb_fft_in_re_arr,
    in_im_arr         => wb_fft_in_im_arr,
    in_val            => wb_fft_in_val,
    out_re_arr        => wb_fft_out_re_arr,
    out_im_arr        => wb_fft_out_im_arr,
    ovflw             => o_ovflw(ceil_log2(c_fft_mode.nof_points)-1 downto 0),
    out_sync          => wb_fft_out_sync,
    out_val           => wb_fft_out_val
  );


end architecture x_casper_wb_fft_axi_1_0_arch;