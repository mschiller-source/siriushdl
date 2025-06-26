--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  dbe_subband_generator_ifft_processor_1_0.vhd
-- Created by: Matthew Schiller
-- Created on: Jan 6, 2025
-- Description: Accepts Data from Scheduler block consisting of nominally 512 FFT cells arriving on a nominally 16x bus
-- This data contains headers with the current settings as programmed by the scheduler block
-- This block accomplishes the following functions
-- 1) Multiplies by a pre-stored coefficient set to apply frequency domain weighting
-- 2) Executes a 512 cell IFFT
-- 3) Decimates by 2 (bringing the rate down to 250MSPS)
-- 4) Removes Overlap cells
-- 5) Multiplies by the NCO value
-- 6) Outputs data as AXI streaming data 16 sample wide I/Q

--------------------------------------------------------------------------------
-- Copyright (C) 2025 Associated Universities, Inc. Washington DC
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use IEEE.math_real.all;
library cern_general_cores;

library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;
use siriushdl.pkg_sirius_avl_def.all;
use work.dbe_subband_generator_pkg_1_0.all;

entity dbe_subband_generator_ifft_processor_1_0 is
  generic(
    g_samples_wide                    : integer range 8 to 32 := 16;
    g_fft_size                        : integer := 8192;
    g_ifft_size                       : integer := 512;
    g_bits_per_sample                 : integer range 8 to 24 := 18

  );
  port(
    i_aximm_clk                   : in std_logic;
    i_aximm_reset                 : in std_logic;
    o_error                       : out std_logic_vector(31 downto 0) := (others => '0');
    o_fft_error                   : out std_logic_vector(31 downto 0) := (others => '0');
    o_fft_ovf_error               : out std_logic_vector(31 downto 0) := (others => '0');
    i_ifftprocI_avl_c_to_w        : in t_avl_mm_c_to_w;
    o_ifftprocI_avl_w_to_c        : out t_avl_mm_w_to_c;
    i_ifftprocQ_avl_c_to_w        : in t_avl_mm_c_to_w;
    o_ifftprocQ_avl_w_to_c        : out t_avl_mm_w_to_c;
       
    
    i_dsp_clk                     : in std_logic; -- dspclock > 500MHz (8GSPS) or >437.5 (7GSPS)  nominally 650MHz
    i_dsp_reset                   : in std_logic;

    -- inputs are assumed to have tstart! and are on dspclk
    -- Data arrives "wide" and is assumed to packed in this order:
    -- Data is assumed to be in normal (spectrum) analzer order
    -- Eg lowest frequency arrives first in S00, and highest frequency
    -- Arrives last in S511

    --    575  540 539  501       71   36   35   00
    -- W0 S15--S15 S14--S14  ... S01--S01  S00--S00
    -- W1 S31--S31 S30--S30  ... S17--S17  S16--S16

    i_inputmessage_axis           : in t_axi_s_c_to_w; 
    o_inputmessage_axis_tready    : out t_axi_s_w_to_c;


    -- debug ports
    o_dbg_ifftin_axis_tdata       : out std_logic_vector((g_bits_per_sample*2*g_samples_wide)-1 downto 0);
    o_dbg_ifftin_axis_tvalid      : out std_logic;
    o_dbg_ifftin_axis_tlast       : out std_logic;

    o_dbg_ifft_axis_tdata         : out std_logic_vector((g_bits_per_sample*2*g_samples_wide)-1 downto 0);
    o_dbg_ifft_axis_tvalid        : out std_logic;
    o_dbg_ifft_axis_tlast         : out std_logic;

    o_dbg_dec_tdata               : out std_logic_vector((g_bits_per_sample*2*g_samples_wide)-1 downto 0);
    o_dbg_dec_tvalid              : out std_logic;
    o_dbg_dec_tlast               : out std_logic;
    
    o_dbg_nco_tdata               : out std_logic_vector((g_bits_per_sample*2*g_samples_wide)-1 downto 0);
    o_dbg_nco_tvalid              : out std_logic;
    o_dbg_nco_tlast               : out std_logic;   

    -- Outputs to IFFT Blocks
    o_outmessage_axis             : out t_axi_s_c_to_w; 
    i_outmessage_axis_tready      : in t_axi_s_w_to_c
  );
end entity dbe_subband_generator_ifft_processor_1_0;

architecture dbe_subband_generator_ifft_processor_1_0_arch of dbe_subband_generator_ifft_processor_1_0 is
constant c_div_fft                : integer := f_log2_ceil(g_fft_size/g_ifft_size);
constant c_samples_in_ram         : integer := g_ifft_size/g_samples_wide;

signal avl_read_dataI_valid       : std_logic_vector(g_samples_wide-1 downto 0);
signal avlread_dataI              : slv_array(g_samples_wide-1 downto 0)(17 downto 0);
signal avl_read_dataQ_valid       : std_logic_vector(g_samples_wide-1 downto 0);
signal avlread_dataQ              : slv_array(g_samples_wide-1 downto 0)(17 downto 0);
signal bandshape_addr             : unsigned(f_log2_ceil(c_samples_in_ram)-1 downto 0);
signal bandshape_addr_d1          : unsigned(f_log2_ceil(c_samples_in_ram)-1 downto 0);
signal input_tready_int           : std_logic;
signal validated_input_valid      : std_logic;

constant c_pipe_delay             : integer := 14;



constant c_message_data_width     : integer := g_samples_wide*2*g_bits_per_sample;
constant c_message_tstrb_length   : integer := c_message_data_width/8;


signal message_to_axi_buf         : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0)); 
signal message_to_axi_buf_tready  : t_axi_s_w_to_c;
signal input_message_sr_start     : std_logic_vector(c_pipe_delay-1 downto 0);
signal input_message_sr_last      : std_logic_vector(c_pipe_delay-1 downto 0);
signal input_message_sr_valid     : std_logic_vector(c_pipe_delay-1 downto 0);
signal input_message_header       : std_logic_vector(c_message_data_width-1 downto 0);
signal input_message_footer       : std_logic_vector(c_message_data_width-1 downto 0);

--signal input_message_sr           : t_array_axi_s_c_to_w(c_pipe_delay-1 downto 0)(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0)); 

signal bandshape_inI              : signed_array(g_samples_wide-1 downto 0)(g_bits_per_sample-1 downto 0);
signal bandshape_inQ              : signed_array(g_samples_wide-1 downto 0)(g_bits_per_sample-1 downto 0);

signal bandshape_roundI           : signed_array(g_samples_wide-1 downto 0)(17 downto 0);
signal bandshape_roundQ           : signed_array(g_samples_wide-1 downto 0)(17 downto 0);
signal bandshape_saturated        : std_logic_vector(2*g_samples_wide-1 downto 0);
signal bandshape_round_valid      : std_logic_vector(g_samples_wide-1 downto 0);
signal bs_fifo_error              : std_logic_vector(4 downto 0);

signal message_to_ifft            : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0)); 
signal message_to_ifft_tready     : t_axi_s_w_to_c;

signal fft_axis_out               : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0)); 
signal fft_axis_out_tready        : t_axi_s_w_to_c;
signal fft_axis_out_valid         : std_logic;

signal decimated_data             : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0)); 
signal decimated_data_d1          : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal decimated_data_d2          : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal decimated_data_d3          : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal decimated_data_d4          : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal decimated_data_d5          : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal decimated_data_d6          : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal decimated_data_d7          : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal decimated_data_d8          : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));

signal dec_gain_inputI            : signed_array(g_samples_wide-1 downto 0)(g_bits_per_sample-1 downto 0);
signal dec_gain_inputQ            : signed_array(g_samples_wide-1 downto 0)(g_bits_per_sample-1 downto 0);
signal predecI                    : signed_array(g_samples_wide-1 downto 0)(g_bits_per_sample-1 downto 0); -- @suppress "Signal predecI is never read"
signal predecQ                    : signed_array(g_samples_wide-1 downto 0)(g_bits_per_sample-1 downto 0); -- @suppress "Signal predecQ is never read"
signal gain_applied_data          : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));

signal nc_nco_sinusoids           : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0)); -- @suppress "Signal nc_nco_sinusoids is never read"


signal word_idx                   : unsigned(f_log2_ceil(g_ifft_size) downto 0);
--signal last_word_to_parse         : unsigned(f_log2_ceil(g_ifft_size) downto 0);
signal first_word_to_parse        : unsigned(f_log2_ceil(g_ifft_size) downto 0);
signal ifft_live_overflow         : std_logic;
signal ifft_sample_lost           : std_logic;
signal ifft_overflow_latched      : std_logic;
signal ifft_sample_lost_latched   : std_logic;
signal postifft_gain              : unsigned(17 downto 0);
signal dI_post_gain               : signed_array(g_samples_wide-1 downto 0)(g_bits_per_sample+18 downto 0);
signal dQ_post_gain               : signed_array(g_samples_wide-1 downto 0)(g_bits_per_sample+18 downto 0);
signal d_post_gain_valid          : std_logic_vector(g_samples_wide-1 downto 0);

signal nco_output                 : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal axi_fifo_error             : std_logic_vector(4 downto 0);
signal dI_post_gainrnd            : signed_array(g_samples_wide-1 downto 0)(g_bits_per_sample-1 downto 0);
signal d_post_gainrnd_valid       : std_logic_vector(g_samples_wide-1 downto 0);
signal d_post_gain_sat            : std_logic_vector(g_samples_wide*2-1 downto 0);
signal dQ_post_gainrnd            : signed_array(g_samples_wide-1 downto 0)(g_bits_per_sample-1 downto 0);
signal fft_axis_out_d1            : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal ifft_overflow_latched_d1   : std_logic;
signal ifft_sample_lost_latched_d1: std_logic;
signal first_word_to_parse_m1     : unsigned(f_log2_ceil(g_ifft_size) downto 0);
signal dec_word_in_range          : std_logic;
signal first_word_to_parse_d1     : unsigned(f_log2_ceil(g_ifft_size) downto 0);
signal nco_error                  : std_logic_vector(1 downto 0);
-- Degree of the polynomial used by the PRNG
constant c_prng_poly_deg : natural := 100;
-- Returns an SLV[100:0] that contains the primitive polynomial x^100 + x^37 + 1
-- This polynomial's state has a sequence length of 2^99-1
function get_prng_poly return std_logic_vector is
  variable v_poly : std_logic_vector(c_prng_poly_deg downto 0);
begin
  v_poly := (others=>'0');
  v_poly(100) := '1';
  v_poly(37)  := '1';
  v_poly(0)   := '1'; -- Unused in the LFSR but maintained for legibility of the polynomial
  return v_poly;
end function;
function get_prng_init_state return slv_array is
  variable v_prng_init_state : slv_array(g_samples_wide-1 downto 0)(c_prng_poly_deg-1 downto 0);
begin
  -- 16 Random numbers between 1 and 2**c_prng_poly_deg-1 statically assigned for repeatability 
  v_prng_init_state(0)  := x"e87bfcdefa80d65b0b48eebe3";
  v_prng_init_state(1)  := x"8956140c755f18ff78b07a8de";
  v_prng_init_state(2)  := x"fa7d5439136d44c97d87aafe6";
  v_prng_init_state(3)  := x"285dc956f1550abd383a1246e";
  v_prng_init_state(4)  := x"c0ba98abdba6e640b338fd0bb";
  v_prng_init_state(5)  := x"a59d03cd66af22b661890d2d1";
  v_prng_init_state(6)  := x"3965aeb360a95cd364c79701d";
  v_prng_init_state(7)  := x"e4976db98569f3e03bcdb6c6d";
  v_prng_init_state(8)  := x"cd256b5377f74862ceac0c533";
  v_prng_init_state(9)  := x"288248496c22217240d8e51ca";
  v_prng_init_state(10) := x"9e8124885b1f81aa34852b111";
  v_prng_init_state(11) := x"a77eba91786afdbcd973f5aa4";
  v_prng_init_state(12) := x"b899db1ef6ec7087bd4bd6c0e";
  v_prng_init_state(13) := x"1431f30d47397d952479f12d6";
  v_prng_init_state(14) := x"09b187c5d1a2ae64724294e7b";
  v_prng_init_state(15) := x"693e11beb2c3fc94851b6cd3b";
  return v_prng_init_state;
end function;
constant c_dither_prng_poly : std_logic_vector(100 downto 0) := get_prng_poly;
constant c_dither_prng_init_state : slv_array(g_samples_wide-1 downto 0)(c_prng_poly_deg-1 downto 0) := get_prng_init_state;



begin

o_ifftprocI_avl_w_to_c.waitrequest                     <= '0';
o_ifftprocQ_avl_w_to_c.waitrequest                     <= '0';
mux_avl_readdata_proc : process(i_aximm_clk)
begin
  if rising_edge(i_aximm_clk) then
    o_ifftprocI_avl_w_to_c.readdatavalid               <= '0';
    o_ifftprocQ_avl_w_to_c.readdatavalid               <= '0';
    for idx in 0 to g_samples_wide-1 loop
      if avl_read_dataI_valid(idx)='1' then
        o_ifftprocI_avl_w_to_c.readdatavalid           <= '1';
        o_ifftprocI_avl_w_to_c.readdata(17 downto 0)   <= avlread_dataI(idx);
      end if;
      if avl_read_dataQ_valid(idx)='1' then
        o_ifftprocQ_avl_w_to_c.readdatavalid           <= '1';
        o_ifftprocQ_avl_w_to_c.readdata(17 downto 0)   <= avlread_dataQ(idx);
      end if;
    end loop;
  end if;
end process mux_avl_readdata_proc;
    




o_inputmessage_axis_tready.tready   <= input_tready_int;
validated_input_valid               <= input_tready_int and i_inputmessage_axis.tvalid;
input_tready_int                    <= message_to_axi_buf_tready.tready;
input_message_proc : process (i_dsp_clk)
variable bandshape_sat_latch    : std_logic;
variable bandshape_sample_loss  : std_logic;
begin
  if rising_edge(i_dsp_clk) then


    input_message_sr_start(0)                             <= i_inputmessage_axis.tstart;
    input_message_sr_start(input_message_sr_start'length-1 downto 1) <= input_message_sr_start(input_message_sr_start'length-2 downto 0);
    input_message_sr_last(0)                              <= i_inputmessage_axis.tlast;
    input_message_sr_last(input_message_sr_last'length-1 downto 1) <= input_message_sr_last(input_message_sr_last'length-2 downto 0);
    input_message_sr_valid(0)                             <= validated_input_valid;
    input_message_sr_valid(input_message_sr_start'length-1 downto 1) <= input_message_sr_valid(input_message_sr_valid'length-2 downto 0);

    if validated_input_valid='1' and i_inputmessage_axis.tstart='1' then
      input_message_header                                <= i_inputmessage_axis.tdata;
    end if;
    if validated_input_valid='1' and i_inputmessage_axis.tlast='1' then
      input_message_footer                                <= i_inputmessage_axis.tdata;
    end if;    

    message_to_axi_buf.tvalid                             <= '0';
    message_to_axi_buf.tstrb                              <= (others => '1');
    message_to_axi_buf.tkeep                              <= (others => '1');
    message_to_axi_buf.tuser                              <= (others => '0');
    message_to_axi_buf.tdest                              <= (others => '0');
    message_to_axi_buf.tid                                <= (others => '0');
    if bandshape_round_valid(0)='1' then
      for idx in 0 to g_samples_wide-1 loop
        message_to_axi_buf.tdata(idx*g_bits_per_sample*2+g_bits_per_sample-1 downto idx*g_bits_per_sample*2)  <= std_logic_vector(bandshape_roundQ(idx));
        message_to_axi_buf.tdata(idx*g_bits_per_sample*2+g_bits_per_sample-1+g_bits_per_sample downto g_bits_per_sample+idx*g_bits_per_sample*2)  <= std_logic_vector(bandshape_roundI(idx));
      end loop;
      message_to_axi_buf.tvalid <= '1';
      message_to_axi_buf.tstart <= '0';
      message_to_axi_buf.tlast  <= '0';
    end if;
    for idx in 0 to bandshape_saturated'length-1 loop
      if bandshape_saturated(idx)= '1' then
        bandshape_sat_latch := '1';
      end if;
    end loop;
    if unsigned(bs_fifo_error)>0 then
      bandshape_sample_loss := '1';
    end if;

    if input_message_sr_valid(input_message_sr_valid'length-1)='1' and input_message_sr_last(input_message_sr_last'length-1)='1' then
      -- add in the overflow flags to the trailer.
      message_to_axi_buf.tdata                                      <= input_message_footer;
      message_to_axi_buf.tdata(c_dbe_subg_ftr_chfilt_mathoverflow)  <= bandshape_sat_latch;
      message_to_axi_buf.tdata(c_dbe_subg_ftr_chfilt_sampleloss)    <= bandshape_sample_loss;
      bandshape_sat_latch   := '0'; -- reset for the next word
      bandshape_sample_loss := '0';
      message_to_axi_buf.tvalid                                     <= '1';
      message_to_axi_buf.tlast                                      <= '1';
      message_to_axi_buf.tstart                                     <= '0';
    end if;
    if input_message_sr_valid(input_message_sr_valid'length-1)='1' and input_message_sr_start(input_message_sr_start'length-1)='1' then
      message_to_axi_buf.tdata                                      <= input_message_header;
      message_to_axi_buf.tvalid                                     <= '1';
      message_to_axi_buf.tlast                                      <= '0';
      message_to_axi_buf.tstart                                     <= '1';
    end if;
  end if;
end process input_message_proc;

bandshape_gen : for idx in 0 to (g_samples_wide-1) generate

signal ram_avlI_wren            : std_logic;
signal ram_avlI_rden            : std_logic;
signal ram_avlI_rden_d1         : std_logic;
signal ram_avlI_rden_d2         : std_logic;
signal ram_avlQ_wren            : std_logic;
signal ram_avlQ_rden            : std_logic;
signal ram_avlQ_rden_d1         : std_logic;
signal ram_avlQ_rden_d2         : std_logic;
signal input_dataI              : signed(g_bits_per_sample-1 downto 0);
signal input_dataQ              : signed(g_bits_per_sample-1 downto 0);
signal input_dataI_d1           : signed(g_bits_per_sample-1 downto 0);
signal input_dataQ_d1           : signed(g_bits_per_sample-1 downto 0);
signal input_dataI_d2           : signed(g_bits_per_sample-1 downto 0);
signal input_dataQ_d2           : signed(g_bits_per_sample-1 downto 0);
signal input_dataI_d3           : signed(g_bits_per_sample-1 downto 0);
signal input_dataQ_d3           : signed(g_bits_per_sample-1 downto 0);
signal input_data_valid_p1      : std_logic;
signal input_data_valid         : std_logic;
signal input_data_valid_d1      : std_logic;
signal input_data_valid_d2      : std_logic;
signal input_data_valid_d3      : std_logic;
signal bandshape_rd_dataI       : signed(17 downto 0);
signal bandshape_rd_dataQ       : signed(17 downto 0);
signal bandshape_rd_dataI_d1    : signed(17 downto 0);
signal bandshape_rd_dataQ_d1    : signed(17 downto 0);
--signal bandshape_rd_dataI_d2    : signed(17 downto 0);
--signal bandshape_rd_dataQ_d2    : signed(17 downto 0);
signal bandshape_cmult_outI     : signed(g_bits_per_sample+18 downto 0);
signal bandshape_cmult_outQ     : signed(g_bits_per_sample+18 downto 0);
signal bandshape_cmult_out_valid: std_logic;


begin
  ram_avlI_wren <=  '1' when i_ifftprocI_avl_c_to_w.avl_write='1' and  i_ifftprocI_avl_c_to_w.address(f_log2_ceil(c_samples_in_ram)+1+f_log2_ceil(g_samples_wide) downto f_log2_ceil(c_samples_in_ram)+2)=idx else
                    '0';
  ram_avlI_rden <=  '1' when i_ifftprocI_avl_c_to_w.avl_read='1' and  i_ifftprocI_avl_c_to_w.address(f_log2_ceil(c_samples_in_ram)+1+f_log2_ceil(g_samples_wide) downto f_log2_ceil(c_samples_in_ram)+2)=idx else
                    '0';                  
  ram_avlQ_wren <=  '1' when i_ifftprocQ_avl_c_to_w.avl_write='1' and  i_ifftprocQ_avl_c_to_w.address(f_log2_ceil(c_samples_in_ram)+1+f_log2_ceil(g_samples_wide) downto f_log2_ceil(c_samples_in_ram)+2)=idx else
                    '0';
  ram_avlQ_rden <=  '1' when i_ifftprocQ_avl_c_to_w.avl_read='1' and  i_ifftprocQ_avl_c_to_w.address(f_log2_ceil(c_samples_in_ram)+1+f_log2_ceil(g_samples_wide) downto f_log2_ceil(c_samples_in_ram)+2)=idx else
                    '0';                  
  
  read_avl_proc : process (i_aximm_clk)
  begin
    if rising_edge(i_aximm_clk) then
      ram_avlI_rden_d1           <= ram_avlI_rden;
      ram_avlI_rden_d2           <= ram_avlI_rden_d1;
      avl_read_dataI_valid(idx)  <= ram_avlI_rden_d2;
      ram_avlQ_rden_d1           <= ram_avlQ_rden;
      ram_avlQ_rden_d2           <= ram_avlQ_rden_d1;
      avl_read_dataQ_valid(idx)  <= ram_avlQ_rden_d2;
    end if;
  end process read_avl_proc;
      
  bandshape_ramI_inst : entity work.dual_port_memory_1_0
    generic map(
      g_data_width               => 18,
      g_size                     => c_samples_in_ram,
      g_reg_inputs_clka          => true,
      g_reg_outputs_clka         => true,
      g_reg_inputs_clkb          => true,
      g_reg_outputs_clkb         => true,
      g_with_byte_enable         => false,
      g_addr_conflict_resolution => "read_first",
      g_init_file                => "",
      g_dual_clock               => true,
      g_fail_if_file_not_found   => false
    )
    port map(
      i_clkA                   => i_aximm_clk,
      i_resetA                 => i_aximm_reset,
      i_byte_write_enable_clkA => (others => '1'),
      i_write_enable_clkA      => ram_avlI_wren,
      i_address_clkA           => i_ifftprocI_avl_c_to_w.address(f_log2_ceil(c_samples_in_ram)+1 downto 2),
      i_wr_data_clkA           => i_ifftprocI_avl_c_to_w.writedata(17 downto 0),
      o_rd_data_clkA           => avlread_dataI(idx),
      i_clkB                   => i_dsp_clk,
      i_resetB                 => i_dsp_reset,
      i_byte_write_enable_clkB => (others => '1'),
      i_write_enable_clkB      => '0',
      i_address_clkB           => bandshape_addr_d1,
      i_wr_data_clkB           => (others => '0'),
      signed(o_rd_data_clkB)   => bandshape_rd_dataI
    );
    bandshape_ramQ_inst : entity work.dual_port_memory_1_0
    generic map(
      g_data_width               => 18,
      g_size                     => c_samples_in_ram,
      g_reg_inputs_clka          => true,
      g_reg_outputs_clka         => true,
      g_reg_inputs_clkb          => true,
      g_reg_outputs_clkb         => true,
      g_with_byte_enable         => false,
      g_addr_conflict_resolution => "read_first",
      g_init_file                => "",
      g_dual_clock               => true,
      g_fail_if_file_not_found   => false
    )
    port map(
      i_clkA                   => i_aximm_clk,
      i_resetA                 => i_aximm_reset,
      i_byte_write_enable_clkA => (others => '1'),
      i_write_enable_clkA      => ram_avlQ_wren,
      i_address_clkA           => i_ifftprocQ_avl_c_to_w.address(f_log2_ceil(c_samples_in_ram)+1 downto 2),
      i_wr_data_clkA           => i_ifftprocQ_avl_c_to_w.writedata(17 downto 0),
      o_rd_data_clkA           => avlread_dataQ(idx),
      i_clkB                   => i_dsp_clk,
      i_resetB                 => i_dsp_reset,
      i_byte_write_enable_clkB => (others => '1'),
      i_write_enable_clkB      => '0',
      i_address_clkB           => bandshape_addr_d1,
      i_wr_data_clkB           => (others => '0'),
      signed(o_rd_data_clkB)   => bandshape_rd_dataQ
    );

    input_data_proc : process (i_dsp_clk)
    begin
      if rising_edge(i_dsp_clk) then
        bandshape_inI(idx)  <= signed(i_inputmessage_axis.tdata(idx*(2*g_bits_per_sample)+(g_bits_per_sample*2)-1 downto idx*(2*g_bits_per_sample) + g_bits_per_sample));
        bandshape_inQ(idx)  <= signed(i_inputmessage_axis.tdata(idx*(2*g_bits_per_sample)+(g_bits_per_sample)-1 downto idx*(2*g_bits_per_sample)));
        -- mask out the tstart and tlast word as those need to be pipelined through to form the output message, which will happen outside of the generate.
        input_data_valid_p1 <= validated_input_valid and not(i_inputmessage_axis.tstart) and not(i_inputmessage_axis.tlast);
        if i_inputmessage_axis.tstart='1' and validated_input_valid='1' then
          bandshape_addr    <= (others => '0');
        elsif validated_input_valid='1' then
          bandshape_addr    <= bandshape_addr + 1;
        end if;
        bandshape_addr_d1   <= bandshape_addr;
        input_data_valid_d1 <= input_data_valid;
        input_dataI         <= bandshape_inI(idx);
        input_dataQ         <= bandshape_inQ(idx);
        input_data_valid    <= input_data_valid_p1;
        input_dataI_d1      <= input_dataI;
        input_dataQ_d1      <= input_dataQ;
        input_data_valid_d2 <= input_data_valid_d1;
        input_dataI_d2      <= input_dataI_d1;
        input_dataQ_d2      <= input_dataQ_d1;
        input_data_valid_d3 <= input_data_valid_d2;
        bandshape_rd_dataI_d1 <= bandshape_rd_dataI;
        bandshape_rd_dataQ_d1 <= bandshape_rd_dataQ;
        --andshape_rd_dataI_d2 <= bandshape_rd_dataI_d1;
        --bandshape_rd_dataQ_d2 <= bandshape_rd_dataQ_d1;        
        input_dataI_d3      <= input_dataI_d2;
        input_dataQ_d3      <= input_dataQ_d2;

      end if;
    end process input_data_proc;

    bandshape_cmult_inst : entity siriushdl.math_complex_mult_1_0
      generic map(
        g_is_xilinx    => false,
        g_inputA_width => g_bits_per_sample,
        g_inputB_width => 18,
        g_conjB        => false,
        g_pipe_width   => 1
      )
      port map(
        i_clk        => i_dsp_clk,
        i_dataA_real => input_dataI_d3,
        i_dataA_imag => input_dataQ_d3,
        i_dataB_real => bandshape_rd_dataI_d1,
        i_dataB_imag => bandshape_rd_dataQ_d1,
        i_data_valid => input_data_valid_d3,
        i_pipe       => "0",
        o_data_real  => bandshape_cmult_outI,
        o_data_imag  => bandshape_cmult_outQ,
        o_data_valid => bandshape_cmult_out_valid,
        o_pipe       => open
      );

      bandshape_roundsat_instI : entity siriushdl.math_round_sat_1_0
        generic map(
          g_input_int_width   => g_bits_per_sample+1,
          g_input_frac_width  => 17,
          g_output_int_width  => g_bits_per_sample-1,
          g_output_frac_width => 0,
          g_do_saturate       => TRUE,
          g_do_rounding       => TRUE,
          g_pipe_width        => 1
        )
        port map(
          i_clk       => i_dsp_clk,
          i_data      => bandshape_cmult_outI,
          i_pipe(0)   => bandshape_cmult_out_valid,
          o_data      => bandshape_roundI(idx), -- @suppress "Incorrect array size in assignment: expected (<g_bits_per_sample>) but was (<18>)"
          o_pipe(0)   => bandshape_round_valid(idx),
          o_saturated => bandshape_saturated(idx)
        );
      
        bandshape_roundsat_instQ : entity siriushdl.math_round_sat_1_0
        generic map(
          g_input_int_width   => g_bits_per_sample+1,
          g_input_frac_width  => 17,
          g_output_int_width  => g_bits_per_sample-1,
          g_output_frac_width => 0,
          g_do_saturate       => TRUE,
          g_do_rounding       => TRUE,
          g_pipe_width        => 1
        )
        port map(
          i_clk       => i_dsp_clk,
          i_data      => bandshape_cmult_outQ,
          i_pipe(0)   => '0',
          o_data      => bandshape_roundQ(idx), -- @suppress "Incorrect array size in assignment: expected (<g_bits_per_sample>) but was (<18>)"
          o_pipe      => open,
          o_saturated => bandshape_saturated(idx+g_samples_wide)
        );    

end generate bandshape_gen;


bsfifo_error_cc_gen : for idx in bs_fifo_error'length-1 downto 0 generate
begin
  fiferr_cc_pulse_sync_1_0_inst : entity work.cc_pulse_sync_1_0
    port map(
      i_clkA                 => i_dsp_clk,
      i_clkA_reset           => i_dsp_reset,
      i_input_pulse_clkA     => bs_fifo_error(idx),
      o_ready_for_pulse_clkA => open,
      o_pulse_ack_clkA       => open,
      i_clkB                 => i_aximm_clk,
      i_clkB_reset           => i_aximm_reset,
      o_output_pulse_clkB    => o_error(idx)
    );
end generate;
axififo_error_cc_gen : for idx in axi_fifo_error'length-1 downto 0 generate
begin
  fiferr_cc_pulse_sync_1_0_inst : entity work.cc_pulse_sync_1_0
    port map(
      i_clkA                 => i_dsp_clk,
      i_clkA_reset           => i_dsp_reset,
      i_input_pulse_clkA     => axi_fifo_error(idx),
      o_ready_for_pulse_clkA => open,
      o_pulse_ack_clkA       => open,
      i_clkB                 => i_aximm_clk,
      i_clkB_reset           => i_aximm_reset,
      o_output_pulse_clkB    => o_error(idx+bs_fifo_error'length)
    );
end generate;
nco_error_cc_gen : for idx in nco_error'length-1 downto 0 generate
begin
  fiferr_cc_pulse_sync_1_0_inst : entity work.cc_pulse_sync_1_0
    port map(
      i_clkA                 => i_dsp_clk,
      i_clkA_reset           => i_dsp_reset,
      i_input_pulse_clkA     => nco_error(idx),
      o_ready_for_pulse_clkA => open,
      o_pulse_ack_clkA       => open,
      i_clkB                 => i_aximm_clk,
      i_clkB_reset           => i_aximm_reset,
      o_output_pulse_clkB    => o_error(idx+bs_fifo_error'length+axi_fifo_error'length)
    );
end generate;
o_error(31 downto bs_fifo_error'length+axi_fifo_error'length+nco_error'length) <= (others => '0');


bs_fifo_error(4 downto 0) <= (others => '0');
message_to_ifft           <= message_to_axi_buf;
message_to_axi_buf_tready <= message_to_ifft_tready;

--bandshape_axi_buf_inst : entity siriushdl.axis_buffer_1_0
--  generic map(
--    g_data_buffsize           => 64,
--    g_meta_buffsize           => 32,
--    g_data_almost_full_thresh => 16,
--    g_meta_almost_full_thresh => 16,
--    g_axi_mode_input          => FALSE,
--    g_tstart_exists           => TRUE,
--    g_packet_mode             => FALSE,
--    g_max_packet_size         => (g_ifft_size/g_samples_wide)+2,
--    g_use_meta_fifo           => false,
--    g_use_tid                 => false,
--    g_use_tuser               => false,
--    g_use_tdest               => false,
--    g_async_fifo              => false
--  )
--  port map(
--    i_axis_wclk               => i_dsp_clk,
--    i_axis_wreset             => i_dsp_reset,
--    i_w00_axis                => message_to_axi_buf,
--    o_w00_axis                => message_to_axi_buf_tready,
--    o_meta_fifo_ovf           => bs_fifo_error(0),
--    o_data_fifo_ovf           => bs_fifo_error(1),
--    i_axis_cclk               => i_dsp_clk,
--    i_axis_creset             => i_dsp_reset,
--    o_c00_axis                => message_to_ifft,
--    i_c00_axis                => message_to_ifft_tready,
--    o_out_fifo_ovf            => bs_fifo_error(2),
--    o_data_fifo_uf            => bs_fifo_error(3),
--    o_meta_fifo_uf            => bs_fifo_error(4),
--    i_read_packet             => '1'
--  );
  o_dbg_ifftin_axis_tdata   <= message_to_ifft.tdata;
  o_dbg_ifftin_axis_tvalid  <= message_to_ifft.tvalid and message_to_ifft_tready.tready;
  o_dbg_ifftin_axis_tlast   <= message_to_ifft.tlast;

ifft_inst : entity work.math_casper_wb_fft_dbe_axi_2_0
  generic map(
    g_do_fft                  => false,
    g_do_dif                  => true,
    g_input_has_tstart        => true,
    g_bitrevoutput            => true,
    g_use_fftshift            => true,
    g_use_seperate            => false,
    g_input_msb_order         => false,
    g_output_msb_order        => false,
    g_wb_factor               => g_samples_wide,
    g_fft_size                => g_ifft_size,
    g_input_width             => g_bits_per_sample,
    g_output_width            => g_bits_per_sample,
    g_guard_w                 => 0,
    g_twiddle_width           => 18,
    g_stage_dat_w             => 18,
    g_ovflw_behav             => "SATURATE",
    g_use_round               => "ROUND",
    g_use_mult_round          => "ROUND",
    g_meta_fifo_depth         => 32,
    g_data_buffsize           => 1024,
    g_data_almost_full_thresh => 768,
    g_use_tid                 => FALSE,
    g_use_tdest               => FALSE,
    g_fft_cell_to_capture_ts  => 0
  )
  port map(
    i_aximm_clk          => i_aximm_clk,
    i_aximm_reset        => i_aximm_reset,
    o_fft_errors_axi_clk => o_fft_error,
    o_fft_overflow_aximm => o_fft_ovf_error,
    i_in_clk             => i_dsp_clk,
    i_in_reset           => i_dsp_reset,
    i_fft_axis_in        => message_to_ifft,
    o_fft_axis_in        => message_to_ifft_tready,
    o_fft_axis_out       => fft_axis_out,
    i_fft_axis_out       => fft_axis_out_tready,
    o_live_overflow_flag => ifft_live_overflow,
    o_live_sample_lost   => ifft_sample_lost
  );
  fft_axis_out_valid  <= fft_axis_out.tvalid and fft_axis_out_tready.tready;
  o_dbg_ifft_axis_tdata   <= fft_axis_out.tdata;
  o_dbg_ifft_axis_tlast   <= fft_axis_out.tlast;
  o_dbg_ifft_axis_tvalid  <= fft_axis_out_valid;

  o_dbg_dec_tdata         <= decimated_data_d4.tdata;
  o_dbg_dec_tlast         <= decimated_data_d4.tlast;
  o_dbg_dec_tvalid        <= decimated_data_d4.tvalid;


  o_dbg_nco_tdata         <= nco_output.tdata;
  o_dbg_nco_tlast         <= nco_output.tlast;
  o_dbg_nco_tvalid        <= nco_output.tvalid;

-- The next step is to decimate the amount programmed by postifft_dec and remove samples based on the subband_overlap
-- The Header should contain the configuration for the overlap
-- So we'll parse the header, reform it to indicate the number of output samples
-- and then grab every sample, every other sample, or every forth sample (we won't support every third for now)
-- We'll treat the overlap value as the ending value for capturing data.
-- The remaining samples from the IFFT will be dropped and not packetized
-- The footer will then be created including fields for the IFFT status 
post_ifft_proc : process (i_dsp_clk)

variable subg_header                : t_dbe_subg_hdr;
variable axi_fifo_latched           : std_logic;
variable gain_sat_latched           : std_logic;
variable words_to_ignore            : unsigned(15 downto 0);
begin
  if rising_edge(i_dsp_clk) then
    decimated_data.tvalid   <= '0';
    if ifft_live_overflow='1' then
      ifft_overflow_latched   <= '1';
    end if;
    if ifft_sample_lost='1' then
      ifft_sample_lost_latched   <= '1';
    end if;
    ifft_overflow_latched_d1    <= ifft_overflow_latched;
    ifft_sample_lost_latched_d1 <= ifft_sample_lost_latched;
    fft_axis_out_d1             <= fft_axis_out;
    fft_axis_out_d1.tvalid      <= fft_axis_out_valid;


    decimated_data.tstart       <= '0';
    if fft_axis_out_d1.tvalid='1' and fft_axis_out_d1.tstart='1' then
      word_idx                  <= (others => '0');
      decimated_data            <= fft_axis_out_d1;
    end if;
    if fft_axis_out_d1.tvalid='1' and fft_axis_out_d1.tstart='0' and fft_axis_out_d1.tlast='0' then
      word_idx                  <= word_idx + 1;
    end if;
    first_word_to_parse_d1      <= first_word_to_parse;
    first_word_to_parse_m1      <= first_word_to_parse_d1-1;
    if word_idx<first_word_to_parse_m1 or word_idx<2 then
      dec_word_in_range         <= '0';
    else
      dec_word_in_range         <= '1';
    end if;
    if fft_axis_out_d1.tvalid='1' and fft_axis_out_d1.tstart='0' and fft_axis_out_d1.tlast='0' and dec_word_in_range='1' then
      --decimated_data        <= fft_axis_out;
      decimated_data.tstart     <= '0';
      decimated_data.tvalid     <= '0';
      decimated_data.tlast      <= '0';
      case subg_header.postifft_dec is
        -- when decimating we don't fix any problems with an IFFT size not being a multiple of the decimation rate
        -- this shouldn't be a problem for IFFT=512, since we don't support /3
        -- 512/1 = 512
        -- 512/2 = 256
        -- 512/4 = 128
        --
        -- Nomainal output size == 448
        -- 448/1 = 448
        -- 448/2 = 224
        -- 448/4 = 112
        when "00" =>    -- decimate by 1  
          decimated_data.tdata  <= fft_axis_out_d1.tdata; -- no change to data
          decimated_data.tvalid <= '1';
        when "01" =>  -- decimate by 2
          if word_idx(0)='0' then -- capture data but don't pass it out
            for idx in 0 to (g_samples_wide/2)-1 loop
              -- pack words into the lowest bits.
              decimated_data.tdata(idx*2*g_bits_per_sample+(2*g_bits_per_sample)-1 downto idx*2*g_bits_per_sample) <= fft_axis_out_d1.tdata(idx*4*g_bits_per_sample+(2*g_bits_per_sample)-1 downto idx*4*g_bits_per_sample);
            end loop;
            decimated_data.tvalid <= '0';
          else
            for idx in 0 to (g_samples_wide/2)-1 loop
              -- pack words into the upper bits.
              decimated_data.tdata((idx+(g_samples_wide/2))*2*g_bits_per_sample+(2*g_bits_per_sample)-1 downto (idx+(g_samples_wide/2))*2*g_bits_per_sample) <= fft_axis_out_d1.tdata(idx*4*g_bits_per_sample+(2*g_bits_per_sample)-1 downto idx*4*g_bits_per_sample);
            end loop;
            decimated_data.tvalid <= '1';
          end if;
        when "10" =>  -- decimate by 3 
          report "Unsupported decimation mode" severity failure;
        when others =>  -- decimate by 4
          report "Unsupported decimation mode" severity failure;
      end case;
    end if;
       
    if fft_axis_out_d1.tvalid='1' and fft_axis_out_d1.tlast='1' then
      decimated_data        <= fft_axis_out_d1;
      decimated_data.tdata(c_dbe_subg_ftr_ifft_mathoverflow) <= ifft_overflow_latched_d1;
      decimated_data.tdata(c_dbe_subg_ftr_ifft_sampleloss)   <= ifft_sample_lost_latched_d1;
      decimated_data.tvalid <= '1';
    end if;
    if fft_axis_out_valid='1' and fft_axis_out.tstart='1' then
      subg_header           := slv_to_subg_hdr(fft_axis_out.tdata(c_dbe_subg_header_width-1 downto 0));
      words_to_ignore       := g_fft_size - subg_header.subband_overlap;
      word_idx              <= to_unsigned(0,word_idx'length);
      case subg_header.postifft_dec is
        when "00" =>    -- decimate by 1
          subg_header.samp_per_pckt := resize(subg_header.subband_overlap(15 downto c_div_fft),subg_header.samp_per_pckt'length);
          
          first_word_to_parse       <= resize(words_to_ignore(15 downto c_div_fft+f_log2_ceil(g_samples_wide)),first_word_to_parse'length);

          --last_word_to_parse        <= resize(subg_header.subband_overlap(15 downto c_div_fft+f_log2_ceil(g_samples_wide)),last_word_to_parse'length);
        when "01" =>  -- decimate by 2
          subg_header.samp_per_pckt := resize(subg_header.subband_overlap(15 downto c_div_fft+1),subg_header.samp_per_pckt'length);
          first_word_to_parse       <= resize(words_to_ignore(15 downto c_div_fft+f_log2_ceil(g_samples_wide)),first_word_to_parse'length);
          --last_word_to_parse        <= resize(subg_header.subband_overlap(15 downto c_div_fft+f_log2_ceil(g_samples_wide)),last_word_to_parse'length);
        when "10" =>  -- decimate by 3 
          report "Unsupported decimation mode" severity failure;
        when others =>  -- decimate by 4
          subg_header.samp_per_pckt := resize(subg_header.subband_overlap(15 downto c_div_fft+2),subg_header.samp_per_pckt'length);
          first_word_to_parse       <= resize(words_to_ignore(15 downto c_div_fft+f_log2_ceil(g_samples_wide)),first_word_to_parse'length);
          --last_word_to_parse        <= resize(subg_header.subband_overlap(15 downto c_div_fft+f_log2_ceil(g_samples_wide)),last_word_to_parse'length);
      end case;
      
      postifft_gain             <= subg_header.post_ifft_gain; 
      --decimated_data            <= fft_axis_out;
      -- override with the new header, with calculated samp_per_pckt sizes
      fft_axis_out_d1.tdata(c_dbe_subg_header_width-1 downto 0) <= subg_hdr_to_slv(subg_header);
      --decimated_data.tvalid     <= '1';
      ifft_overflow_latched     <= ifft_live_overflow;
      ifft_sample_lost_latched  <= ifft_sample_lost;
    end if;
    decimated_data_d1 <= decimated_data;
    decimated_data_d2 <= decimated_data_d1;
    decimated_data_d3 <= decimated_data_d2;
    decimated_data_d4 <= decimated_data_d3;
    decimated_data_d5 <= decimated_data_d4;
    decimated_data_d6 <= decimated_data_d5;
    decimated_data_d7 <= decimated_data_d6;
    decimated_data_d8 <= decimated_data_d7;
    gain_applied_data <= decimated_data_d8;
    if d_post_gainrnd_valid(0)='1' then
      for idx in 0 to (g_samples_wide)-1 loop
        gain_applied_data.tdata(idx*2*g_bits_per_sample+(2*g_bits_per_sample)-1 downto idx*2*g_bits_per_sample+g_bits_per_sample) <= std_logic_vector(dI_post_gainrnd(idx));
        gain_applied_data.tdata(idx*2*g_bits_per_sample+(g_bits_per_sample)-1 downto idx*2*g_bits_per_sample)                     <= std_logic_vector(dQ_post_gainrnd(idx));
      end loop;
    end if;
    if unsigned(axi_fifo_error)>0 then
      axi_fifo_latched  := '1';
    end if;
    if unsigned(d_post_gain_sat)>0 then
      gain_sat_latched  := '1';
    end if;
    if decimated_data_d8.tvalid='1' and decimated_data_d8.tlast='1' then
      gain_applied_data.tdata(c_dbe_subg_post_nco_sampleloss) <= axi_fifo_latched;
      gain_applied_data.tdata(c_dbe_subg_post_nco_mathoverflow) <= gain_sat_latched;
    end if;
    if decimated_data_d8.tvalid='1' and decimated_data_d8.tstart='1' then
      axi_fifo_latched  := '0';
      gain_sat_latched  := '0';
    end if;

  end if;
end process post_ifft_proc;


-- Alright three steps left
-- 1) Multiply by the IFFT Gain
-- 2) Pass data through the NCO (if it's implemented)
-- 3) Apply Final Gain
postIFFTGain_gen : for idx in 0 to (g_samples_wide-1) generate


signal input_dataI_d1           : signed(g_bits_per_sample-1 downto 0);
signal input_dataQ_d1           : signed(g_bits_per_sample-1 downto 0);
signal input_dataI_d2           : signed(g_bits_per_sample-1 downto 0);
signal input_dataQ_d2           : signed(g_bits_per_sample-1 downto 0);
signal input_data_valid         : std_logic;
signal input_data_valid_d1      : std_logic;
signal input_data_valid_d2      : std_logic;

signal gain_to_mult             : unsigned(17 downto 0);
signal gain_to_mult_d1          : unsigned(17 downto 0);
signal gain_to_mult_d2          : signed(18 downto 0);

signal gain_cmult_outI          : signed(g_bits_per_sample+18 downto 0);
signal gain_cmult_outQ          : signed(g_bits_per_sample+18 downto 0);
signal gain_cmult_out_valid     : std_logic;

begin
  post_ifft_gain_proc : process (i_dsp_clk)
  begin
    if rising_edge(i_dsp_clk) then
      gain_to_mult        <= postifft_gain;
      predecI(idx)        <= signed(fft_axis_out.tdata(idx*(2*g_bits_per_sample)+(g_bits_per_sample*2)-1 downto idx*(2*g_bits_per_sample) + g_bits_per_sample));
      predecQ(idx)        <= signed(fft_axis_out.tdata(idx*(2*g_bits_per_sample)+(g_bits_per_sample)-1 downto idx*(2*g_bits_per_sample)));

      dec_gain_inputI(idx)<= signed(decimated_data.tdata(idx*(2*g_bits_per_sample)+(g_bits_per_sample*2)-1 downto idx*(2*g_bits_per_sample) + g_bits_per_sample));
      dec_gain_inputQ(idx)<= signed(decimated_data.tdata(idx*(2*g_bits_per_sample)+(g_bits_per_sample)-1 downto idx*(2*g_bits_per_sample)));
      -- mask out the tstart and tlast word as those need to be pipelined through to form the output message, which will happen outside of the generate.
      input_data_valid    <= decimated_data.tvalid and not(decimated_data.tstart) and not(decimated_data.tlast);

      input_dataI_d1      <= dec_gain_inputI(idx);
      input_dataQ_d1      <= dec_gain_inputQ(idx);
      input_data_valid_d1 <= input_data_valid;
      gain_to_mult_d1     <= gain_to_mult;

      input_dataI_d2      <= input_dataI_d1;
      input_dataQ_d2      <= input_dataQ_d1;
      gain_to_mult_d2     <= signed(resize(gain_to_mult_d1,19));
      input_data_valid_d2 <= input_data_valid_d1;


      gain_cmult_outI     <= input_dataI_d2*gain_to_mult_d2;
      gain_cmult_outQ     <= input_dataQ_d2*gain_to_mult_d2;
      gain_cmult_out_valid<= input_data_valid_d2;

      dI_post_gain(idx)       <= gain_cmult_outI;
      dQ_post_gain(idx)       <= gain_cmult_outQ;
      d_post_gain_valid(idx)  <= gain_cmult_out_valid;

    end if;
  end process post_ifft_gain_proc;

  gain_roundsat_instI : entity siriushdl.math_round_sat_1_0
  generic map(
    g_input_int_width   => g_bits_per_sample+2,
    g_input_frac_width  => 16,
    g_output_int_width  => g_bits_per_sample-1,
    g_output_frac_width => 0,
    g_do_saturate       => TRUE,
    g_do_rounding       => TRUE,
    g_pipe_width        => 1
  )
  port map(
    i_clk       => i_dsp_clk,
    i_data      => dI_post_gain(idx),
    i_pipe(0)   => d_post_gain_valid(idx),
    o_data      => dI_post_gainrnd(idx), -- @suppress "Incorrect array size in assignment: expected (<g_bits_per_sample>) but was (<18>)"
    o_pipe(0)   => d_post_gainrnd_valid(idx),
    o_saturated => d_post_gain_sat(idx)
  );

  gain_roundsat_instQ : entity siriushdl.math_round_sat_1_0
  generic map(
    g_input_int_width   => g_bits_per_sample+2,
    g_input_frac_width  => 16,
    g_output_int_width  => g_bits_per_sample-1,
    g_output_frac_width => 0,
    g_do_saturate       => TRUE,
    g_do_rounding       => TRUE,
    g_pipe_width        => 1
  )
  port map(
    i_clk       => i_dsp_clk,
    i_data      => dQ_post_gain(idx),
    i_pipe(0)   => '0',
    o_data      => dQ_post_gainrnd(idx), -- @suppress "Incorrect array size in assignment: expected (<g_bits_per_sample>) but was (<18>)"
    o_pipe      => open,
    o_saturated => d_post_gain_sat(idx+g_samples_wide)
  );   

end generate postIFFTGain_gen;

-- The NCO should be implemented here.
--nco_output <= gain_applied_data;
sg_nco_inst : entity siriushdl.dbe_subband_generator_nco_1_0
  generic map(
    g_mult_axi_data_pipe_style => 1,
    g_nco_axi_data_pipe_style  => 1,
    g_samples_wide             => g_samples_wide,
    g_bits_per_sample          => g_bits_per_sample,
    g_phase_bits               => 36,
    g_lut_depth_log            => 12,
    g_dither_scalar_log        => 23,--g_phase_bits-g_lut_depth_log-2+1,
    g_dither_prng_poly         => c_dither_prng_poly,
    g_max_phase_dither_bits    => 8,
    g_dither_prng_init_state   => c_dither_prng_init_state
  )
  port map(
    i_dsp_clk                     => i_dsp_clk,
    i_dsp_srst                    => i_dsp_reset,
    i_data_complex_axi_s          => gain_applied_data,
    o_data_complex_axi_s_tready   => open,
    o_data_complex_axi_s          => nco_output,
    i_data_complex_axi_s_tready   => fft_axis_out_tready,
    o_data_sinusoids_axi_s        => nc_nco_sinusoids,
    i_data_sinusoids_axi_s_tready.tready => '1',
    o_axi_hdr_iff_decim_err       => nco_error(0),
    o_serialization_err           => nco_error(1)
  );


ifft_proc_axi_output_inst : entity siriushdl.axis_buffer_1_0
  generic map(
    g_data_buffsize           => g_ifft_size,
    g_meta_buffsize           => 32,
    g_data_almost_full_thresh => 2*(g_ifft_size/g_samples_wide),
    g_meta_almost_full_thresh => 16,
    g_axi_mode_input          => FALSE,
    g_axi_mode_output         => True,
    g_tstart_exists           => TRUE,
    g_packet_mode             => FALSE,
    g_max_packet_size         => (g_ifft_size/g_samples_wide)+2,
    g_use_meta_fifo           => false,
    g_use_tid                 => false,
    g_use_tuser               => false,
    g_use_tdest               => false,
    g_async_fifo              => false
  )
  port map(
    i_axis_wclk               => i_dsp_clk,
    i_axis_wreset             => i_dsp_reset,
    i_w00_axis                => nco_output,
    o_w00_axis                => fft_axis_out_tready, -- this bypasses the gain and goes back to the FFT
    o_meta_fifo_ovf           => axi_fifo_error(0),
    o_data_fifo_ovf           => axi_fifo_error(1),
    i_axis_cclk               => i_dsp_clk,
    i_axis_creset             => i_dsp_reset,
    o_c00_axis                => o_outmessage_axis,
    i_c00_axis                => i_outmessage_axis_tready,
    o_out_fifo_ovf            => axi_fifo_error(2),
    o_data_fifo_uf            => axi_fifo_error(3),
    o_meta_fifo_uf            => axi_fifo_error(4),
    i_read_packet             => '1'
  );


end architecture dbe_subband_generator_ifft_processor_1_0_arch;
