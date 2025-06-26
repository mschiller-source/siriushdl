--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
--  Comments on a few generics:
--
--    g_mult_axi_data_pipe_style:
--
--      0 ==> Use flop-based pipeline to transport full AXI messages through the data path pre NCO.
--            The latency of the pipeline pre-NCO is about 48 clock cycles which would require
--            i_data_complex_axi_s.tdata'length * 48 flops to fully transport data.
--
--      1 ==> Use RAM-based FIFO to transport full AXI messages through the data path pre NCO
--            The latency of the pipeline pre-NCO is about 48 clock cycles which would require
--            i_data_complex_axi_s.tdata'length / 40 Intel M20K RAMs to store the full AXI messages.
--
--      2 ==> Use MLAB-based FIFO to transport full AXI messages through the data path pre NCO
--            The latency of the pipeline pre-NCO is about 48 clock cycles which would require
--            i_data_complex_axi_s.tdata'length / 20 * 2 Intel MLABs RAMs to store the full AXI messages.

--    g_nco_axi_data_pipe_style:
--
--      0 ==> Use flop-based pipeline to transport AXI headers/trailers through the data path pre NCO.
--            The latency of the pipeline pre-NCO is about 48 clock cycles which would require
--            i_data_complex_axi_s.tdata'length * 48 flops to fully transport data.
--
--      1 ==> Use RAM-based FIFO to transport AXI headers/trailers through the data path pre NCO
--            The latency of the pipeline pre-NCO is about 48 clock cycles which would require
--            i_data_complex_axi_s.tdata'length / 40 Intel M20K RAMs to store the AXI headers/trailers.
--
--      2 ==> Use MLAB-based FIFO to transport AXI headers/trailers through the data path pre NCO
--            The latency of the pipeline pre-NCO is about 48 clock cycles which would require
--            i_data_complex_axi_s.tdata'length / 20 * 2 Intel MLABs RAMs to store the AXI headers/trailers.
--
--  Algorithm:
--    1. Parse header at start of message from AXI-S IF
--
--    Steps 2 - 4 are serialized to minimize DSP block consumption
--    -------
--      2. Generate a unique initial phase for each NCO based on the decimation rate.
--      3. Multiply post-IFFT decimation sample number by the requested phase increment (from the header)
--      4. Add the requested starting phase (from the header)
--    -------
--
--    5. Distribute the initial phase and other parameters to the NCOs.
--    6. Collect results and output on AXI-S interface
--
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
  use siriushdl.dbe_subband_generator_pkg_1_0.all;

entity dbe_subband_generator_nco_1_0 is
  generic (
    g_mult_axi_data_pipe_style : natural range 0 to 2;
    g_nco_axi_data_pipe_style  : natural range 0 to 2;
    g_samples_wide             : natural;
    g_bits_per_sample          : natural range 8 to 24;
    g_phase_bits               : natural range 1 to 36;
    g_lut_depth_log            : natural;
    g_dither_scalar_log        : natural;
    g_dither_prng_poly         : std_logic_vector;
    g_max_phase_dither_bits    : natural;
    g_dither_prng_init_state   : slv_array(g_samples_wide-1 downto 0)
  );
  port (
    -------------------------------
    -- DSP Clock Domain
    -------------------------------
    i_dsp_clk                   : in  std_logic;
    i_dsp_srst                  : in  std_logic;

    -- Input Data IF
    i_data_complex_axi_s        : in  t_axi_s_c_to_w;
    o_data_complex_axi_s_tready : out t_axi_s_w_to_c;

    -- Output Data IF
    o_data_complex_axi_s        : out t_axi_s_c_to_w;
    i_data_complex_axi_s_tready : in  t_axi_s_w_to_c; -- @suppress "Unused port: i_data_complex_axi_s_tready is not used in siriushdl.dbe_subband_generator_nco_1_0(rtl)"

    -- Output Sinusoid IF
    o_data_sinusoids_axi_s          : out t_axi_s_c_to_w;
    i_data_sinusoids_axi_s_tready   : in  t_axi_s_w_to_c; -- @suppress "Unused port: i_data_sinusoids_axi_s_tready is not used in siriushdl.dbe_subband_generator_nco_1_0(rtl)"

    -- Status
    o_axi_hdr_iff_decim_err     : out std_logic;
    o_serialization_err         : out std_logic
  );
end entity;

architecture rtl of dbe_subband_generator_nco_1_0 is

  --------------------------------------------
  -- Constants
  --------------------------------------------
  constant c_samples_wide_log2         : natural := f_log2_ceil(g_samples_wide);
  constant c_max_decim_frac_bits       : natural := 6;

  constant c_pre_pipe_lat              : natural := 5;
  constant c_wide_mult_lat             : natural := 28;
  constant c_post_pipe_lat             : natural := g_samples_wide+3;
  constant c_nco_lat                   : natural := 20;

  constant c_mult_axi_data_fifo_depth_log : natural := f_log2_ceil(c_pre_pipe_lat + c_wide_mult_lat + c_post_pipe_lat);
  constant c_nco_axi_data_fifo_depth_log  : natural := f_log2_ceil(c_nco_lat);

  constant c_mult_pipe_hdr_en_lsb      : natural := 0;
  constant c_mult_pipe_hdr_en_msb      : natural := c_mult_pipe_hdr_en_lsb; -- 1 bit
  constant c_mult_pipe_data_en_lsb     : natural := c_mult_pipe_hdr_en_msb + 1;
  constant c_mult_pipe_data_en_msb     : natural := c_mult_pipe_data_en_lsb; -- 1 bit
  constant c_mult_pipe_trlr_en_lsb     : natural := c_mult_pipe_data_en_msb + 1;
  constant c_mult_pipe_trlr_en_msb     : natural := c_mult_pipe_trlr_en_lsb; -- 1 bit
  constant c_mult_pipe_phase_inc_lsb   : natural := c_mult_pipe_trlr_en_msb + 1;
  constant c_mult_pipe_phase_inc_msb   : natural := c_mult_pipe_phase_inc_lsb + g_phase_bits-1;
  constant c_mult_pipe_dither_en_lsb   : natural := c_mult_pipe_phase_inc_msb + 1;
  constant c_mult_pipe_dither_en_msb   : natural := c_mult_pipe_dither_en_lsb + g_max_phase_dither_bits-1;
  constant c_mult_pipe_phase_start_lsb : natural := c_mult_pipe_dither_en_msb + 1;
  constant c_mult_pipe_phase_start_msb : natural := c_mult_pipe_phase_start_lsb + g_phase_bits-1;
  constant c_mult_pipe_ifft_decim_lsb  : natural := c_mult_pipe_phase_start_msb + 1;
  constant c_mult_pipe_ifft_decim_msb  : natural := c_mult_pipe_ifft_decim_lsb + c_dbe_subg_hdr_postifftdec_msb-c_dbe_subg_hdr_postifftdec_lsb;
  constant c_mult_pipe_axi_data_lsb    : natural := c_mult_pipe_ifft_decim_msb + 1;
  constant c_mult_pipe_axi_data_msb    : natural := c_mult_pipe_axi_data_lsb + i_data_complex_axi_s.tdata'length-1;

  constant c_nco_pipe_hdr_en_lsb       : natural := 0;
  constant c_nco_pipe_hdr_en_msb       : natural := c_nco_pipe_hdr_en_lsb; -- 1 bit
  constant c_nco_pipe_data_en_lsb      : natural := c_nco_pipe_hdr_en_msb + 1;
  constant c_nco_pipe_data_en_msb      : natural := c_nco_pipe_data_en_lsb; -- 1 bit
  constant c_nco_pipe_trlr_en_lsb      : natural := c_nco_pipe_data_en_msb + 1;
  constant c_nco_pipe_trlr_en_msb      : natural := c_nco_pipe_trlr_en_lsb; -- 1 bit
  constant c_nco_pipe_axi_data_lsb     : natural := c_nco_pipe_trlr_en_msb + 1;
  constant c_nco_pipe_axi_data_msb     : natural := c_nco_pipe_axi_data_lsb + i_data_complex_axi_s.tdata'length-1;

  --------------------------------------------
  -- Functions
  --------------------------------------------
  function get_ram_style(ram_style : natural) return string is
  begin
    if(ram_style=1) then
      return "M20K";
    elsif(ram_style=2) then
      return "MLAB";
    else
      report "dbe_subband_generator_nco_1_0.vhd: Unsupported RAM style!" severity failure;
      return "ERROR";
    end if;
  end function; 

  -- If using the wide_mult pipeline structure to pass AXI data, need a wider bus
  function f_get_mult_pipe_width(mult_axi_data_pipe_style : natural) return natural is
  begin
    if(mult_axi_data_pipe_style/=0) then
      return c_mult_pipe_axi_data_msb+1;
    else
      return c_mult_pipe_ifft_decim_msb+1;
    end if;
  end function; 

  constant c_mult_pipe_width : natural := f_get_mult_pipe_width(g_mult_axi_data_pipe_style);

  -- If using the NCO's pipeline structure to pass AXI data, need a wider bus
  function f_get_nco_pipe_width(nco_axi_data_pipe_style : natural) return natural is
  begin
    if(nco_axi_data_pipe_style/=0) then
      return c_nco_pipe_axi_data_msb+1;
    else
      return c_nco_pipe_trlr_en_msb+1;
    end if;
  end function; 

  constant c_nco_pipe_width : natural := f_get_nco_pipe_width(g_nco_axi_data_pipe_style);

  function f_get_axi_format_pipe_lat(nco_axi_data_pipe_style : natural) return natural is
  begin
    if(nco_axi_data_pipe_style/=0) then
      return 3;
    else
      return 1;
    end if;
  end function;

  constant c_axi_format_pipe_lat : natural := f_get_axi_format_pipe_lat(g_nco_axi_data_pipe_style);

  --------------------------------------------
  -- Signals
  --------------------------------------------
  attribute ramstyle : string;

  -------------------------------
  -- Multiplier AXI FIFO Signals
  -------------------------------
  signal mult_axi_data_fifo_wr_en_reg   : std_logic;
  signal mult_axi_data_fifo_wr_addr_reg : unsigned(c_mult_axi_data_fifo_depth_log-1 downto 0);
  signal mult_axi_data_fifo_wr_data_reg : std_logic_vector(i_data_complex_axi_s.tdata'range);
  signal mult_axi_data_fifo             : slv_array(2**c_mult_axi_data_fifo_depth_log-1 downto 0)(i_data_complex_axi_s.tdata'range);
  signal mult_axi_data_fifo_rd_addr_reg : unsigned(c_mult_axi_data_fifo_depth_log-1 downto 0);
  signal mult_axi_data_fifo_rd_data     : std_logic_vector(i_data_complex_axi_s.tdata'range);
  signal mult_axi_data_fifo_rd_data_reg : std_logic_vector(i_data_complex_axi_s.tdata'range);
  attribute ramstyle of mult_axi_data_fifo : signal is get_ram_style(g_mult_axi_data_pipe_style);

  -------------------------------
  -- Pre Multiplier Signals
  -------------------------------
  -- Pipelines
  signal pre_axi_data_pipe              : slv_array(c_pre_pipe_lat-1 downto 0)(i_data_complex_axi_s.tdata'range);
  signal pre_hdr_en_pipe                : std_logic_vector(c_pre_pipe_lat-1 downto 1);
  signal pre_data_en_pipe               : std_logic_vector(c_pre_pipe_lat-1 downto 1);
  signal pre_trlr_en_pipe               : std_logic_vector(c_pre_pipe_lat-1 downto 1);
  signal pre_hdr_sample_number_pipe     : unsigned_array(c_pre_pipe_lat-1 downto 2)(c_dbe_subg_hdr_sampnum_msb-c_dbe_subg_hdr_sampnum_lsb downto 0);
  signal pre_ifft_decim_pipe            : unsigned_array(c_pre_pipe_lat-1 downto 2)(c_dbe_subg_hdr_postifftdec_msb-c_dbe_subg_hdr_postifftdec_lsb downto 0);
  signal pre_phase_inc_pipe             : unsigned_array(c_pre_pipe_lat-1 downto 2)(c_dbe_subg_hdr_nco_freq_msb-c_dbe_subg_hdr_nco_freq_lsb downto 0);
  signal pre_phase_start_pipe           : unsigned_array(c_pre_pipe_lat-1 downto 2)(c_dbe_subg_hdr_nco_phase_msb-c_dbe_subg_hdr_nco_phase_lsb downto 0);
  signal pre_dither_en_pipe             : unsigned_array(c_pre_pipe_lat-1 downto 2)(c_dbe_subg_hdr_nco_dither_msb-c_dbe_subg_hdr_nco_dither_lsb downto 0);
  signal serialize_en_pipe              : std_logic_vector(c_pre_pipe_lat-1 downto 2);

  -- Assigned in Pre Stage 0
  signal hdr_sample_number_reg          : unsigned(c_dbe_subg_hdr_sampnum_msb-c_dbe_subg_hdr_sampnum_lsb downto 0);
  signal hdr_post_ifft_decim_reg        : unsigned(c_dbe_subg_hdr_postifftdec_msb-c_dbe_subg_hdr_postifftdec_lsb downto 0);
  signal phase_inc_mult                 : unsigned(c_dbe_subg_hdr_nco_freq_msb-c_dbe_subg_hdr_nco_freq_lsb+c_samples_wide_log2 downto 0); -- @suppress "Signal phase_inc_mult is never read"
  signal phase_inc_reg                  : unsigned(c_dbe_subg_hdr_nco_freq_msb-c_dbe_subg_hdr_nco_freq_lsb downto 0);
  signal phase_start_reg                : unsigned(c_dbe_subg_hdr_nco_phase_msb-c_dbe_subg_hdr_nco_phase_lsb downto 0);
  signal dither_en_reg                  : unsigned(c_dbe_subg_hdr_nco_dither_msb-c_dbe_subg_hdr_nco_dither_lsb downto 0);
  signal mult_axi_data_fifo_wr_en       : std_logic; 
  signal mult_axi_data_fifo_wr_addr     : unsigned(c_mult_axi_data_fifo_depth_log-1 downto 0);
  signal mult_axi_data_fifo_wr_data     : std_logic_vector(i_data_complex_axi_s.tdata'range);

  -- Assigned in Pre Stage 1
  type t_serialize_state is (
    idle,
    serialize
  );
  signal serialize_state                : t_serialize_state;
  signal pre_sample_cnt                 : unsigned(c_samples_wide_log2-1 downto 0);

  -- Assigned in Pre Stage 2
  -- In 125 MSPS mode, samples are spaced by 8 ns. The sample number format is really a timestamp with 125 pS granularity
  -- which means each sample increments by 64. The largest number we need to multiply by represents an offset of
  -- (g_samples_wide-1) * 64 which requires c_samples_wide_log2 + 6 bits.
  signal sample_offset                  : unsigned(c_samples_wide_log2+6-1 downto 0);

  -- Assigned in Pre Stage 3
  signal sample_number                  : unsigned(c_dbe_subg_hdr_sampnum_msb-c_dbe_subg_hdr_sampnum_lsb downto 0);

  -------------------------------
  -- Init Phase Multiplier
  -------------------------------
  signal pre_mult_data                  : std_logic_vector(c_mult_pipe_width-1 downto 0);
  signal phase_inc_resized              : unsigned(g_phase_bits-1 downto 0);
  signal phase_mult_valid               : std_logic;
  signal phase_mult_mod                 : unsigned(g_phase_bits+c_max_decim_frac_bits-1 downto 0);
  signal post_mult_data                 : std_logic_vector(c_mult_pipe_width-1 downto 0);

  -------------------------------
  -- Post Multiplier Signals
  -------------------------------
  -- Pipelines
  signal post_hdr_en_pipe               : std_logic_vector(c_post_pipe_lat-1 downto 0);
  signal post_data_en_pipe              : std_logic_vector(c_post_pipe_lat-1 downto 0);
  signal post_trlr_en_pipe              : std_logic_vector(c_post_pipe_lat-1 downto 0);
  signal post_phase_inc_pipe            : unsigned_array(c_post_pipe_lat-1 downto 0)(g_phase_bits-1 downto 0);
  signal post_dither_en_pipe            : unsigned_array(c_post_pipe_lat-1 downto 0)(g_max_phase_dither_bits-1 downto 0);
  signal post_ifft_decim_pipe           : slv_array(c_post_pipe_lat-1 downto 0)(c_dbe_subg_hdr_postifftdec_msb-c_dbe_subg_hdr_postifftdec_lsb downto 0);
  signal post_axi_data_pipe             : slv_array(c_post_pipe_lat-1 downto 0)(i_data_complex_axi_s.tdata'range);
  signal post_phase_start               : unsigned(g_phase_bits-1 downto 0);
  signal phase_mult_valid_pipe          : std_logic_vector(c_post_pipe_lat-1 downto 0);
  signal phase_mult_mod_reg             : unsigned(g_phase_bits+c_max_decim_frac_bits-1 downto 0);

  -- Assigned in Post Stage 0
  signal post_sample_cnt                : unsigned(c_samples_wide_log2-1 downto 0);
  signal init_phase                     : unsigned(g_phase_bits+c_max_decim_frac_bits downto 0);

  -- Assigned in Post Stage 1
  signal nco_init_phase_norm            : unsigned_tensor(g_samples_wide-1 downto 0)(c_post_pipe_lat-1 downto 2)(g_phase_bits-1 downto 0);

  -- Assigned in Post Stage g_samples_wide
  signal mult_axi_data_fifo_rd_addr     : unsigned(c_mult_axi_data_fifo_depth_log-1 downto 0);
  signal nco_axi_data_fifo_wr_en        : std_logic;
  signal nco_axi_data_fifo_wr_addr      : unsigned(c_nco_axi_data_fifo_depth_log-1 downto 0);
  signal nco_axi_data_fifo_wr_data      : std_logic_vector(i_data_complex_axi_s.tdata'range);
 
   -------------------------------
   -- NCO AXI FIFO Signals
  -------------------------------
  signal nco_axi_data_fifo_wr_en_reg    : std_logic;
  signal nco_axi_data_fifo_wr_addr_reg  : unsigned(c_nco_axi_data_fifo_depth_log-1 downto 0);
  signal nco_axi_data_fifo_wr_data_reg  : std_logic_vector(i_data_complex_axi_s.tdata'range);
  signal nco_axi_data_fifo              : slv_array(2**c_nco_axi_data_fifo_depth_log-1 downto 0)(i_data_complex_axi_s.tdata'range);
  signal nco_axi_data_fifo_rd_addr_reg  : unsigned(c_nco_axi_data_fifo_depth_log-1 downto 0);
  signal nco_axi_data_fifo_rd_data      : std_logic_vector(i_data_complex_axi_s.tdata'range);
  signal nco_axi_data_fifo_rd_data_reg  : std_logic_vector(i_data_complex_axi_s.tdata'range);
  attribute ramstyle of nco_axi_data_fifo : signal is get_ram_style(g_nco_axi_data_pipe_style);

  -------------------------------
  -- NCO Signals
  -------------------------------
  signal post_phase_inc_mult            : unsigned(g_phase_bits-1 downto 0);
  -- These are only assigned for the first NCO out of the g_samples_wide instances
  signal nco_hdr_trlr_data              : std_logic_vector(i_data_complex_axi_s.tdata'range);
  signal nco_trlr_en                    : std_logic;
  signal nco_data_en                    : std_logic;
  signal nco_hdr_en                     : std_logic;

  signal nco_data_valid                 : std_logic;
  signal nco_data_cosine                : signed_array(g_samples_wide-1 downto 0)(g_bits_per_sample-1 downto 0);
  signal nco_data_real                  : signed_array(g_samples_wide-1 downto 0)(g_bits_per_sample-1 downto 0);
  signal nco_data_sine                  : signed_array(g_samples_wide-1 downto 0)(g_bits_per_sample-1 downto 0);
  signal nco_data_imag                  : signed_array(g_samples_wide-1 downto 0)(g_bits_per_sample-1 downto 0);

  -------------------------------
  -- AXI Message Formatting Signals
  -------------------------------
  signal nco_axi_data_fifo_rd_addr      : unsigned(c_nco_axi_data_fifo_depth_log-1 downto 0);
  signal nco_data_cosine_pipe           : signed_tensor(c_axi_format_pipe_lat-1 downto 0)(g_samples_wide-1 downto 0)(g_bits_per_sample-1 downto 0);
  signal nco_data_real_pipe             : signed_tensor(c_axi_format_pipe_lat-1 downto 0)(g_samples_wide-1 downto 0)(g_bits_per_sample-1 downto 0);
  signal nco_data_sine_pipe             : signed_tensor(c_axi_format_pipe_lat-1 downto 0)(g_samples_wide-1 downto 0)(g_bits_per_sample-1 downto 0);
  signal nco_data_imag_pipe             : signed_tensor(c_axi_format_pipe_lat-1 downto 0)(g_samples_wide-1 downto 0)(g_bits_per_sample-1 downto 0);
  signal nco_data_valid_pipe            : std_logic_vector(c_axi_format_pipe_lat-1 downto 0);
  signal nco_hdr_en_pipe                : std_logic_vector(c_axi_format_pipe_lat-1 downto 0);
  signal nco_data_en_pipe               : std_logic_vector(c_axi_format_pipe_lat-1 downto 0);
  signal nco_trlr_en_pipe               : std_logic_vector(c_axi_format_pipe_lat-1 downto 0);
begin

  -- This block is pipelined such that it can always accept data
  o_data_complex_axi_s_tready.tready <= '1';

  -- Generate a FIFO if not using the flop-based pipeline
  gen_mult_axi_data_fifo : if(g_mult_axi_data_pipe_style/=0) generate
  begin
    p_wide_mult_axi_data_fifo : process(i_dsp_clk)
    begin
      if(i_dsp_clk'event and i_dsp_clk='1') then
        
        ----------------------------------
        -- Inferred RAM 
        ----------------------------------
        -- Write Port
        mult_axi_data_fifo_wr_en_reg   <= mult_axi_data_fifo_wr_en;
        mult_axi_data_fifo_wr_addr_reg <= mult_axi_data_fifo_wr_addr;
        mult_axi_data_fifo_wr_data_reg <= mult_axi_data_fifo_wr_data;

        -- RAM
        if(mult_axi_data_fifo_wr_en_reg='1') then
          mult_axi_data_fifo(to_integer(mult_axi_data_fifo_wr_addr_reg)) <= mult_axi_data_fifo_wr_data_reg;
        end if;
        mult_axi_data_fifo_rd_data <= mult_axi_data_fifo(to_integer(mult_axi_data_fifo_rd_addr_reg));

        -- Read Port 
        mult_axi_data_fifo_rd_addr_reg <= mult_axi_data_fifo_rd_addr;
        mult_axi_data_fifo_rd_data_reg <= mult_axi_data_fifo_rd_data;
        ----------------------------------
        ----------------------------------
      end if;
    end process;
  else generate
    mult_axi_data_fifo_rd_data_reg <= (others=>'0');
  end generate;

  -------------------------------
  -- Config Serialization
  -------------------------------
  -- Process Description:
  --  - Pipelines for non-control data prior to wide multiplier
  --  - Process doesn't use a reset to reduce logic and reset line fan-out
  --  - Values from these pipelines must be qualified by a control signal
  --    such as data_start_pipe(*) or data_valid_pipe(*)
  p_pre_mult_data_pipelines : process(i_dsp_clk)
  begin
    if(i_dsp_clk'event and i_dsp_clk='1') then
      ------------------------------
      -- Pipelines
      ------------------------------
      -- These samples are assigned in Stage 0 making them available in Stage 1
      -- Assign them to the pipelines for Stage 2
      pre_phase_inc_pipe(2)         <= phase_inc_reg;
      pre_phase_start_pipe(2)       <= phase_start_reg;
      pre_dither_en_pipe(2)         <= dither_en_reg;
      pre_ifft_decim_pipe(2)        <= hdr_post_ifft_decim_reg;
      pre_hdr_sample_number_pipe(2) <= hdr_sample_number_reg;

      pre_phase_inc_pipe(c_pre_pipe_lat-1 downto 3)         <= pre_phase_inc_pipe(c_pre_pipe_lat-2 downto 2);
      pre_phase_start_pipe(c_pre_pipe_lat-1 downto 3)       <= pre_phase_start_pipe(c_pre_pipe_lat-2 downto 2);
      pre_dither_en_pipe(c_pre_pipe_lat-1 downto 3)         <= pre_dither_en_pipe(c_pre_pipe_lat-2 downto 2);
      pre_ifft_decim_pipe(c_pre_pipe_lat-1 downto 3)        <= pre_ifft_decim_pipe(c_pre_pipe_lat-2 downto 2);
      pre_hdr_sample_number_pipe(c_pre_pipe_lat-1 downto 3) <= pre_hdr_sample_number_pipe(c_pre_pipe_lat-2 downto 2);
      
      -- Capture directly from the input
      -- Control signals are formed using the i_data_complex_axi_s inputs in stage 0
      -- which makes the registered outputs available in stage 1. Assign data directly from the input (i_data_complex_axi_s.tdata)
      -- to the data pipeline starting with stage 1 to align with control signals.
      pre_axi_data_pipe(1)                         <= i_data_complex_axi_s.tdata;
      pre_axi_data_pipe(c_pre_pipe_lat-1 downto 2) <= pre_axi_data_pipe(c_pre_pipe_lat-2 downto 1);
    end if;
  end process;

  phase_inc_mult <= unsigned(i_data_complex_axi_s.tdata(c_dbe_subg_hdr_nco_freq_msb downto c_dbe_subg_hdr_nco_freq_lsb)) & resize("0", c_samples_wide_log2);

  -- Process Description:
  --  - Parses AXI-S message header for NCO init phase data
  --  - Generates and serializes NCO config data to wide multiplier
  p_pre_mult_serializer : process(i_dsp_clk)
    procedure reset is
    begin
      -- Pipelines
      pre_hdr_en_pipe            <= (others=>'0');
      pre_data_en_pipe           <= (others=>'0');
      pre_trlr_en_pipe           <= (others=>'0');
      serialize_en_pipe          <= (others=>'0');
      -- Assigned in Pre Stage 0
      hdr_sample_number_reg      <= (others=>'0');
      hdr_post_ifft_decim_reg    <= (others=>'0');
      phase_inc_reg              <= (others=>'0');
      phase_start_reg            <= (others=>'0');
      dither_en_reg              <= (others=>'0');
      mult_axi_data_fifo_wr_en   <= '0';
      mult_axi_data_fifo_wr_addr <= (others=>'0');
      mult_axi_data_fifo_wr_data <= (others=>'0');
      -- Assigned in Pre Stage 1
      serialize_state            <= idle;
      pre_sample_cnt             <= (others=>'0');
      o_serialization_err        <= '0';
      -- Assiged in Pre Stage 2
      sample_offset              <= (others=>'0');
      o_axi_hdr_iff_decim_err    <= '0';
      -- Assigned in Pre Stage 3
      sample_number              <= (others=>'0');
    end procedure;
  begin
    if(i_dsp_clk'event and i_dsp_clk='1') then
      if(i_dsp_srst='1') then
        reset;
      else
        ------------------------------
        -- Pipelines
        ------------------------------
        pre_hdr_en_pipe(c_pre_pipe_lat-1 downto 2)  <= pre_hdr_en_pipe(c_pre_pipe_lat-2 downto 1);
        pre_data_en_pipe(c_pre_pipe_lat-1 downto 2) <= pre_data_en_pipe(c_pre_pipe_lat-2 downto 1);
        pre_trlr_en_pipe(c_pre_pipe_lat-1 downto 2) <= pre_trlr_en_pipe(c_pre_pipe_lat-2 downto 1);
        serialize_en_pipe(c_pre_pipe_lat-1 downto 3) <= serialize_en_pipe(c_pre_pipe_lat-2 downto 2);

        ------------------------------
        -- Pre Stage 0
        ------------------------------
        -- AXI messages have 3 part format: header, data, footer 
        pre_hdr_en_pipe(1)  <= i_data_complex_axi_s.tvalid and i_data_complex_axi_s.tstart;
        pre_data_en_pipe(1) <= i_data_complex_axi_s.tvalid and not(i_data_complex_axi_s.tstart) and not(i_data_complex_axi_s.tlast);
        pre_trlr_en_pipe(1) <= i_data_complex_axi_s.tvalid and i_data_complex_axi_s.tlast;

        if(i_data_complex_axi_s.tvalid='1' and i_data_complex_axi_s.tstart='1') then
          hdr_sample_number_reg   <= unsigned(i_data_complex_axi_s.tdata(c_dbe_subg_hdr_sampnum_msb downto c_dbe_subg_hdr_sampnum_lsb));
          hdr_post_ifft_decim_reg <= unsigned(i_data_complex_axi_s.tdata(c_dbe_subg_hdr_postifftdec_msb downto c_dbe_subg_hdr_postifftdec_lsb));
          --phase_inc_reg           <= phase_inc_mult(phase_inc_reg'range);
          phase_inc_reg           <= unsigned(i_data_complex_axi_s.tdata(c_dbe_subg_hdr_nco_freq_msb downto c_dbe_subg_hdr_nco_freq_lsb));
          phase_start_reg         <= unsigned(i_data_complex_axi_s.tdata(c_dbe_subg_hdr_nco_phase_msb downto c_dbe_subg_hdr_nco_phase_lsb));
          dither_en_reg           <= unsigned(i_data_complex_axi_s.tdata(c_dbe_subg_hdr_nco_dither_msb downto c_dbe_subg_hdr_nco_dither_lsb));
        end if;

        -- Always write valid data to the mult FIFO
        -- It will be read out after calculating starting conditions for the math_nco_with_cmult block
        mult_axi_data_fifo_wr_en   <= i_data_complex_axi_s.tvalid;
        mult_axi_data_fifo_wr_data <= i_data_complex_axi_s.tdata;
        if(mult_axi_data_fifo_wr_en='1') then
          mult_axi_data_fifo_wr_addr <= mult_axi_data_fifo_wr_addr + 1;
        end if;

        ------------------------------
        -- Pre Stage 1
        ------------------------------
        case(serialize_state) is
          when idle =>
            o_serialization_err <= '0'; -- DEFAULT
            serialize_en_pipe(2) <= '0'; -- DEFAULT
            if(pre_hdr_en_pipe(1)='1') then
              pre_sample_cnt <= to_unsigned(0,pre_sample_cnt'length);
              serialize_en_pipe(2)  <= '1';
              serialize_state <= serialize;
            end if;

          when serialize =>
            serialize_en_pipe(2)  <= '1';
            pre_sample_cnt <= pre_sample_cnt + 1;

            if(pre_hdr_en_pipe(1)='1') then
              report "dbe_subband_generator_nco_1_0.vhd: 15 cycles between tstarts required!" severity failure;
              o_serialization_err <= '1';
            end if;

            if(pre_sample_cnt=2**c_samples_wide_log2-2) then
              serialize_state <= idle;
            end if;
        end case;

        ------------------------------
        -- Pre Stage 2
        ------------------------------
        -- Generate unique offsets for each NCO based on the decimation rate
        o_axi_hdr_iff_decim_err <= '0'; -- DEFAULT
        if(pre_ifft_decim_pipe(2)="00") then
          -- No decimation (500 MSPS)
          -- Each sample occurs 2 ns apart in time --> 16 increments of 125 pS in the timestamp
          sample_offset <= resize(pre_sample_cnt & "0000",sample_offset'length);
        elsif(pre_ifft_decim_pipe(2)="01") then
          -- Decimate by 2 (250 MSPS)
          -- Each sample occurs 4 ns apart in time --> 32 increments of 125 pS in the timestamp
          sample_offset <= resize(pre_sample_cnt & "00000",sample_offset'length);
        elsif(pre_ifft_decim_pipe(2)="11") then
          -- Decimate by 4 (125 MSPS)
          -- Each sample occurs 8 ns apart in time --> 64 increments of 125 pS in the timestamp
          sample_offset <= resize(pre_sample_cnt & "000000",sample_offset'length);
        else
          -- Error
          o_axi_hdr_iff_decim_err <= '1';
          -- Default to no decimation
          -- No decimation (500 MSPS)
          -- Each sample occurs 2 ns apart in time --> 16 increments of 125 pS in the timestamp
          sample_offset <= resize(pre_sample_cnt & "0000",sample_offset'length);
        end if;

        ------------------------------
        -- Pre Stage 3
        ------------------------------
        sample_number <= pre_hdr_sample_number_pipe(3) + sample_offset;

      end if;
    end if;
  end process;

  -------------------------------
  -- Sample Number Phase Multiplier
  -------------------------------
  -- Depending on the decimation rate, the fixed point location changes. We need up to 36 bits to set the initial phase.
  -- 125 MSPS mode has the number fractional bits U58.6. phase_inc has 35 fractional bits (U0.35).
  -- Need at least 42 bits of sample_number input to ensure we get 42 bits of fractional significance in the output.
  -- For example, if phase_inc is 0x0_0000_0001, all 42 bits of the input are transported to the output (via multiplies).
  -- This allows us to take the most significant g_phase_bits (up to 36) bits of the fractional portion of the output as the initial phase.

  -- Either trim or extend the parsed field to match the requested number of output bits
  phase_inc_resized <= resize(pre_phase_inc_pipe(c_pre_pipe_lat-1),phase_inc_resized'length);

  -- The latency of the math_mult_wide_1_0 changes based on the requested number of inputs bits
  -- Package all the info we want to use at the output of the multiplier and pass it along through
  -- the multiplier too.
  
  -- Optionally pass full AXI data through the wide_mult pipe
  gen_pre_mult_axi_data_pipe : if(g_mult_axi_data_pipe_style=0) generate
  begin
    pre_mult_data(c_mult_pipe_axi_data_msb    downto c_mult_pipe_axi_data_lsb)    <= pre_axi_data_pipe(c_pre_pipe_lat-1);
  end generate;

  -- Always pass some data through the wide_mult pipe
  pre_mult_data(c_mult_pipe_ifft_decim_msb  downto c_mult_pipe_ifft_decim_lsb)  <= std_logic_vector(pre_ifft_decim_pipe(c_pre_pipe_lat-1));
  pre_mult_data(c_mult_pipe_phase_start_msb downto c_mult_pipe_phase_start_lsb) <= std_logic_vector(pre_phase_start_pipe(c_pre_pipe_lat-1)); -- @suppress "Incorrect array size in assignment: expected (<g_phase_bits>) but was (<36>)"
  pre_mult_data(c_mult_pipe_dither_en_msb   downto c_mult_pipe_dither_en_lsb)   <= std_logic_vector(pre_dither_en_pipe(c_pre_pipe_lat-1)); -- @suppress "Incorrect array size in assignment: expected (<g_max_phase_dither_bits>) but was (<8>)"
  pre_mult_data(c_mult_pipe_phase_inc_msb   downto c_mult_pipe_phase_inc_lsb)   <= std_logic_vector(pre_phase_inc_pipe(c_pre_pipe_lat-1)(g_phase_bits-1 downto 0));
  pre_mult_data(c_mult_pipe_trlr_en_lsb)                                        <= pre_trlr_en_pipe(c_pre_pipe_lat-1);
  pre_mult_data(c_mult_pipe_data_en_lsb)                                        <= pre_data_en_pipe(c_pre_pipe_lat-1);
  pre_mult_data(c_mult_pipe_hdr_en_lsb)                                         <= pre_hdr_en_pipe(c_pre_pipe_lat-1);

  sample_number_phase_mult : entity siriushdl.math_mult_wide_1_0
    generic map(
      g_inputA_width  => g_phase_bits+c_max_decim_frac_bits,
      g_inputB_width  => g_phase_bits,
      g_output_width  => g_phase_bits+c_max_decim_frac_bits,
      g_pipe_width    => pre_mult_data'length
    )
    port map(
      i_clk           => i_dsp_clk,

      i_dataA         => sample_number(g_phase_bits+c_max_decim_frac_bits-1 downto 0),
      i_dataB         => phase_inc_resized, --resize(phase_inc_resized(g_phase_bits-1 downto c_samples_wide_log2),g_phase_bits),
      i_data_valid    => serialize_en_pipe(c_pre_pipe_lat-1),
      i_pipe          => pre_mult_data,

      o_data          => phase_mult_mod,
      o_data_valid    => phase_mult_valid,
      o_pipe          => post_mult_data 
    );

  -------------------------------
  -- Config Deserialization
  -------------------------------
  -- Process Description:
  --  - Pipelines for non-control data after wide multiplier
  --  - Process doesn't use a reset to reduce logic and reset line fan-out
  --  - Values from these pipelines must be qualified by a control signal
  --    such as data_start_pipe(*) or data_valid_pipe(*)
  p_post_mult_data_pipelines : process(i_dsp_clk)
  begin
    if(i_dsp_clk'event and i_dsp_clk='1') then
      ------------------------------
      -- Pipelines
      ------------------------------
      post_phase_start <= unsigned(post_mult_data(c_mult_pipe_phase_start_msb downto c_mult_pipe_phase_start_lsb)); -- Don't need a pipline, use immediately

      post_phase_inc_pipe(0) <= unsigned(post_mult_data(c_mult_pipe_phase_inc_msb downto c_mult_pipe_phase_inc_lsb));
      post_phase_inc_pipe(c_post_pipe_lat-1 downto 1) <= post_phase_inc_pipe(c_post_pipe_lat-2 downto 0);

      post_dither_en_pipe(0) <= unsigned(post_mult_data(c_mult_pipe_dither_en_msb downto c_mult_pipe_dither_en_lsb));
      post_dither_en_pipe(c_post_pipe_lat-1 downto 1) <= post_dither_en_pipe(c_post_pipe_lat-2 downto 0);

      post_ifft_decim_pipe(0) <= post_mult_data(c_mult_pipe_ifft_decim_msb downto c_mult_pipe_ifft_decim_lsb);
      post_ifft_decim_pipe(c_post_pipe_lat-1 downto 1) <= post_ifft_decim_pipe(c_post_pipe_lat-2 downto 0);

      -- If using the wide_mult pipe, seed the post-mult pipeline with the pipe data
      if(g_mult_axi_data_pipe_style=0) then
        post_axi_data_pipe(0) <= post_mult_data(c_mult_pipe_axi_data_msb downto c_mult_pipe_axi_data_lsb);
      else
        post_axi_data_pipe(0) <= (others=>'0');
      end if;
      post_axi_data_pipe(c_post_pipe_lat-1 downto 1)  <= post_axi_data_pipe(c_post_pipe_lat-2 downto 0);

      phase_mult_mod_reg <= phase_mult_mod;
    end if;
  end process;

  -- Process Description:
  --  - Finalizes computation of NCO's initial phase
  --  - Deserializes wide multiply op and normalizes latency such that
  --    the load_config happens for all NCOs on same cycle
  p_post_mult_deserializer : process(i_dsp_clk)
    procedure reset is
    begin
      -- Pipelines
      phase_mult_valid_pipe          <= (others=>'0');
      post_hdr_en_pipe               <= (others=>'0');
      post_data_en_pipe              <= (others=>'0');
      post_trlr_en_pipe              <= (others=>'0');
      -- Assigned in Stage 0
      init_phase                     <= (others=>'0');
      post_sample_cnt                <= (others=>'0');
      -- Assigned in Stage 1
      nco_init_phase_norm            <= (others=>(others=>(others=>'0')));
      -- Assigned in Stage g_sampeles_wide
      mult_axi_data_fifo_rd_addr     <= (others=>'0');
      -- Assignedin Stage g_samples_wide+???
      nco_axi_data_fifo_wr_en        <= '0';
      nco_axi_data_fifo_wr_addr      <= (others=>'0');
      nco_axi_data_fifo_wr_data      <= (others=>'0');
    end procedure;
  begin
    if(i_dsp_clk'event and i_dsp_clk='1') then
      if(i_dsp_srst='1') then
        reset;
      else
        ------------------------------
        -- Pipelines
        ------------------------------
        phase_mult_valid_pipe(0) <= phase_mult_valid;
        phase_mult_valid_pipe(c_post_pipe_lat-1 downto 1) <= phase_mult_valid_pipe(c_post_pipe_lat-2 downto 0);

        post_hdr_en_pipe(0) <= post_mult_data(c_mult_pipe_hdr_en_lsb);
        post_hdr_en_pipe(c_post_pipe_lat-1 downto 1)  <= post_hdr_en_pipe(c_post_pipe_lat-2 downto 0);

        post_data_en_pipe(0) <= post_mult_data(c_mult_pipe_data_en_lsb);
        post_data_en_pipe(c_post_pipe_lat-1 downto 1)  <= post_data_en_pipe(c_post_pipe_lat-2 downto 0);

        post_trlr_en_pipe(0) <= post_mult_data(c_mult_pipe_trlr_en_lsb);
        post_trlr_en_pipe(c_post_pipe_lat-1 downto 1)  <= post_trlr_en_pipe(c_post_pipe_lat-2 downto 0);

        ------------------------------
        -- Post Stage 0
        ------------------------------
        if(phase_mult_valid_pipe(0) ='1') then
          -- Need to align the significance of the phase_start offset according to the decimation rate which changes where the fixed point is
          if(post_ifft_decim_pipe(0)="00") then
            -- No decimation (500 MSPS)
            -- Each sample occurs 2 ns apart in time --> 16 increments of 125 pS in the timestamp
            -- Sample Number (U60.4) from header introduced 4 fractional bits for a total of 40
            init_phase <= resize(phase_mult_mod_reg,init_phase'length) + resize(post_phase_start & "0000",init_phase'length);
          elsif(post_ifft_decim_pipe(0)="01") then
            -- Decimate by 2 (250 MSPS)
            -- Each sample occurs 4 ns apart in time --> 32 increments of 125 pS in the timestamp
            -- Sample Number (U59.5) from header introduced 5 fractional bit for a total of 41
            init_phase <= resize(phase_mult_mod_reg,init_phase'length) + resize(post_phase_start & "00000",init_phase'length);
          else -- post_ifft_decim_pipe(0)="11"
            -- Decimate by 4 (125 MSPS)
            -- Each sample occurs 8 ns apart in time --> 64 increments of 125 pS in the timestamp
            -- Sample Number (U58.6) from header introduced 6 fractional bits for a total of 42
            init_phase <= resize(phase_mult_mod_reg,init_phase'length) + resize(post_phase_start & "000000",init_phase'length);
          end if;

          if(post_hdr_en_pipe(0)='1') then
            post_sample_cnt <= to_unsigned(0,post_sample_cnt'length);
          else
            -- Saturate count at 2**c_samples_wide_log2
            if(post_sample_cnt/=2**c_samples_wide_log2-1) then
              post_sample_cnt <= post_sample_cnt + 1;
            end if;
          end if;
        end if;

        ------------------------------
        -- Post Stage 1
        ------------------------------
        if(phase_mult_valid_pipe(1) ='1') then
          -- init_phase is calculated serially.
          -- Assign each unique phase to a delay normalization pipeline.
          -- Each sample is assigned to a progressively shorter position in the pipeline
          -- such that data is deserialized by the end of the pipeline
          for sample in 0 to g_samples_wide-1 loop
            if(post_sample_cnt=to_unsigned(sample,post_sample_cnt'length)) then
              -- Generate initial phase based on decimate rate (which changes the number of fractional bits)
              -- Make sure to use the highest significance of the fractional bits to the initial phase
              if(post_ifft_decim_pipe(1)="00") then
                -- No decimation (500 MSPS)
                -- Each sample occurs 2 ns apart in time --> 16 increments of 125 pS in the timestamp
                -- Sample Number (U60.4) from header introduced 4 fractional bits
                nco_init_phase_norm(sample)(2+sample) <= init_phase(g_phase_bits+4-1 downto 4);
              elsif(post_ifft_decim_pipe(1)="01") then
                -- Decimate by 2 (250 MSPS)
                -- Each sample occurs 4 ns apart in time --> 32 increments of 125 pS in the timestamp
                -- Sample Number (U59.5) from header introduced 5 fractional bits
                nco_init_phase_norm(sample)(2+sample) <= init_phase(g_phase_bits+5-1 downto 5);
              else -- post_ifft_decim_pipe(1)="11"
                -- Decimate by 4 (125 MSPS)
                -- Each sample occurs 8 ns apart in time --> 64 increments of 125 pS in the timestamp
                -- Sample Number (U58.6) from header introduced 6 fractional bits
                nco_init_phase_norm(sample)(2+sample) <= init_phase(g_phase_bits+6-1 downto 6);
              end if;
            end if;
          end loop;
        end if;

        ------------------------------
        -- Delay Equalization
        ------------------------------
        for sample in 0 to g_samples_wide-1 loop
          for delay in 2+sample to c_post_pipe_lat-2 loop
            nco_init_phase_norm(sample)(delay+1) <= nco_init_phase_norm(sample)(delay);
          end loop;
        end loop;

        ------------------------------
        -- Mult AXI FIFO Reads
        ------------------------------
        -- Initiate reads such that AXI data aligns with the final deserialized NCO metadata
        if(post_hdr_en_pipe(c_post_pipe_lat-4)='1' or
           post_data_en_pipe(c_post_pipe_lat-4)='1' or
           post_trlr_en_pipe(c_post_pipe_lat-4)='1') then
          mult_axi_data_fifo_rd_addr <= mult_axi_data_fifo_rd_addr + 1;
        end if;

        ------------------------------
        -- NCO AXI FIFO Writes
        ------------------------------
        -- Only need to write the header/trailer info to this FIFO
        nco_axi_data_fifo_wr_en <= '0'; -- DEFAULT
        if(post_hdr_en_pipe(c_post_pipe_lat-1)='1' or
           post_trlr_en_pipe(c_post_pipe_lat-1)='1') then
          nco_axi_data_fifo_wr_en <= '1';
        end if;

        nco_axi_data_fifo_wr_data <= mult_axi_data_fifo_rd_data_reg;

        if(nco_axi_data_fifo_wr_en='1') then
          nco_axi_data_fifo_wr_addr <= nco_axi_data_fifo_wr_addr + 1;
        end if;

      end if;
    end if;
  end process;
  
  -- Generate a FIFO if not using the flop-based pipeline
  gen_nco_axi_data_fifo : if(g_nco_axi_data_pipe_style/=0) generate
  begin
    p_wide_nco_axi_data_fifo : process(i_dsp_clk)
    begin
      if(i_dsp_clk'event and i_dsp_clk='1') then
        
        ----------------------------------
        -- Inferred RAM 
        ----------------------------------
        -- Write Port
        nco_axi_data_fifo_wr_en_reg   <= nco_axi_data_fifo_wr_en;
        nco_axi_data_fifo_wr_addr_reg <= nco_axi_data_fifo_wr_addr;
        nco_axi_data_fifo_wr_data_reg <= nco_axi_data_fifo_wr_data;

        -- RAM
        if(nco_axi_data_fifo_wr_en_reg='1') then
          nco_axi_data_fifo(to_integer(nco_axi_data_fifo_wr_addr_reg)) <= nco_axi_data_fifo_wr_data_reg;
        end if;
        nco_axi_data_fifo_rd_data <= nco_axi_data_fifo(to_integer(nco_axi_data_fifo_rd_addr_reg));

        -- Read Port 
        nco_axi_data_fifo_rd_addr_reg <= nco_axi_data_fifo_rd_addr;
        nco_axi_data_fifo_rd_data_reg <= nco_axi_data_fifo_rd_data;
        ----------------------------------
        ----------------------------------
      end if;
    end process;
  else generate
    nco_axi_data_fifo_rd_data_reg <= (others=>'0');
  end generate;

  -------------------------------
  -- NCO Instances
  -------------------------------
  -- Multiply the phase_inc by the the number of samples per word
  post_phase_inc_mult <= resize(post_phase_inc_pipe(c_post_pipe_lat-1) & resize("0", c_samples_wide_log2), g_phase_bits);

  gen_nco_per_sample : for nco in 0 to g_samples_wide-1 generate
    signal pre_nco_data     : std_logic_vector(c_nco_pipe_width-1 downto 0);
    signal post_nco_data    : std_logic_vector(c_nco_pipe_width-1 downto 0);
    signal data_complex     : std_logic_vector(2*g_bits_per_sample-1 downto 0);
    signal data_imag        : signed(g_bits_per_sample-1 downto 0);
    signal data_real        : signed(g_bits_per_sample-1 downto 0);
    signal nco_data_valid_i : std_logic;
  begin
    -- Format input pipe data to pass header and trailer through
    -- Only need to assign for the first NCO
    gen_nco_pipe_data : if(nco=0) generate
      -- Optionally pass full AXI data through the NCO pipe
      gen_nco_pipe_axi_data : if(g_nco_axi_data_pipe_style=0) generate
        pre_nco_data(c_nco_pipe_axi_data_msb downto c_nco_pipe_axi_data_lsb) <= post_axi_data_pipe(c_post_pipe_lat-1);
        nco_hdr_trlr_data <= post_nco_data(c_nco_pipe_axi_data_msb downto c_nco_pipe_axi_data_lsb);
      else generate
        nco_hdr_trlr_data <= nco_axi_data_fifo_rd_data_reg;
      end generate;

      -- Always pass some data through the pipe
      pre_nco_data(c_nco_pipe_trlr_en_lsb) <= post_trlr_en_pipe(c_post_pipe_lat-1);
      pre_nco_data(c_nco_pipe_data_en_lsb) <= post_data_en_pipe(c_post_pipe_lat-1);
      pre_nco_data(c_nco_pipe_hdr_en_lsb)  <= post_hdr_en_pipe(c_post_pipe_lat-1);

      nco_data_valid    <= nco_data_valid_i;
      nco_trlr_en       <= post_nco_data(c_nco_pipe_trlr_en_lsb);
      nco_data_en       <= post_nco_data(c_nco_pipe_data_en_lsb);
      nco_hdr_en        <= post_nco_data(c_nco_pipe_hdr_en_lsb);
    else generate
      pre_nco_data <= (others=>'0');
    end generate;

    -- Assign one complex sample (of which there are g_samples_wide) from the AXI word to the NCO 
    gen_nco_data_src : if(g_mult_axi_data_pipe_style=0) generate
    begin
      data_complex <= post_axi_data_pipe(c_post_pipe_lat-1)((nco+1)*2*g_bits_per_sample-1 downto (nco)*2*g_bits_per_sample);
    else generate
      data_complex <= mult_axi_data_fifo_rd_data_reg((nco+1)*2*g_bits_per_sample-1 downto (nco)*2*g_bits_per_sample);
    end generate;
    data_real    <= signed(data_complex(2*g_bits_per_sample-1 downto g_bits_per_sample));
    data_imag    <= signed(data_complex(g_bits_per_sample-1 downto 0));

    nco_inst : entity siriushdl.math_nco_with_cmult_1_0
      generic map(
        g_bits_per_sample        => g_bits_per_sample,
        g_phase_accum_bits       => g_phase_bits,
        g_lut_depth_log          => g_lut_depth_log,
        g_dither_scalar_log      => g_dither_scalar_log,
        g_dither_prng_poly       => g_dither_prng_poly,
        g_dither_prng_init_state => g_dither_prng_init_state(nco),
        g_max_phase_dither_bits  => g_max_phase_dither_bits,
        g_pipe_width             => pre_nco_data'length
      )
      port map(
        -------------------------------
        -- DSP Clock Domain
        -------------------------------
        i_dsp_clk                      => i_dsp_clk,
        i_dsp_srst                     => i_dsp_srst,

        -- Input Data Config
        i_load_config                  => post_hdr_en_pipe(c_post_pipe_lat-1),
        i_start_phase                  => nco_init_phase_norm(nco)(c_post_pipe_lat-1),
        i_phase_inc                    => post_phase_inc_mult, --post_phase_inc_pipe(c_post_pipe_lat-1),
        i_dither_bit_enable            => post_dither_en_pipe(c_post_pipe_lat-1),

        -- Input Data
        i_data_valid                   => post_data_en_pipe(c_post_pipe_lat-1),
        i_data_real                    => data_real, 
        i_data_imag                    => data_imag,
        i_pipe                         => pre_nco_data,

        -- Output Data IF
        o_data_valid                   => nco_data_valid_i,
        o_data_cosine                  => nco_data_cosine(nco),
        o_data_real                    => nco_data_real(nco),
        o_data_sine                    => nco_data_sine(nco),
        o_data_imag                    => nco_data_imag(nco),
        o_pipe                         => post_nco_data

      );
  end generate;

  -------------------------------
  -- AXI-S Output Formatting
  -------------------------------
  -- Process Description:
  --  - Inserts NCO data between header and trailer from input messages
  p_axi_out : process(i_dsp_clk)
    procedure reset is
    begin
      nco_data_cosine_pipe        <= (others=>(others=>(others=>'0')));
      nco_data_real_pipe          <= (others=>(others=>(others=>'0')));
      nco_data_sine_pipe          <= (others=>(others=>(others=>'0')));
      nco_data_imag_pipe          <= (others=>(others=>(others=>'0')));
      nco_data_valid_pipe         <= (others=>'0');
      nco_hdr_en_pipe             <= (others=>'0');
      nco_data_en_pipe            <= (others=>'0');
      nco_trlr_en_pipe            <= (others=>'0');
      nco_axi_data_fifo_rd_addr   <= (others=>'0');
      o_data_complex_axi_s.tvalid <= '0';
      o_data_complex_axi_s.tdata  <= (o_data_complex_axi_s.tdata'range => '0');
      o_data_complex_axi_s.tstrb  <= (o_data_complex_axi_s.tstrb'range => '1');
      o_data_complex_axi_s.tkeep  <= (o_data_complex_axi_s.tkeep'range => '1');
      o_data_complex_axi_s.tstart <= '0';
      o_data_complex_axi_s.tlast  <= '0'; 
      o_data_complex_axi_s.tid    <= (o_data_complex_axi_s.tid'range => '0');
      o_data_complex_axi_s.tdest  <= (o_data_complex_axi_s.tdest'range => '0');
      o_data_complex_axi_s.tuser  <= (o_data_complex_axi_s.tuser'range => '0');
      o_data_sinusoids_axi_s.tvalid   <= '0';
      o_data_sinusoids_axi_s.tdata    <= (o_data_sinusoids_axi_s.tdata'range => '0');
      o_data_sinusoids_axi_s.tstrb    <= (o_data_sinusoids_axi_s.tstrb'range => '1');
      o_data_sinusoids_axi_s.tkeep    <= (o_data_sinusoids_axi_s.tkeep'range => '1');
      o_data_sinusoids_axi_s.tstart   <= '0';
      o_data_sinusoids_axi_s.tlast    <= '0'; 
      o_data_sinusoids_axi_s.tid      <= (o_data_sinusoids_axi_s.tid'range => '0');
      o_data_sinusoids_axi_s.tdest    <= (o_data_sinusoids_axi_s.tdest'range => '0');
      o_data_sinusoids_axi_s.tuser    <= (o_data_sinusoids_axi_s.tuser'range => '0');
    end procedure;
  begin
    if(i_dsp_clk'event and i_dsp_clk='1') then
      if(i_dsp_srst='1') then
        reset;
      else

        ------------------------------
        -- Pipelines
        ------------------------------
        nco_data_cosine_pipe(0) <= nco_data_cosine;
        nco_data_cosine_pipe(c_axi_format_pipe_lat-1 downto 1) <= nco_data_cosine_pipe(c_axi_format_pipe_lat-2 downto 0);

        nco_data_real_pipe(0) <= nco_data_real;
        nco_data_real_pipe(c_axi_format_pipe_lat-1 downto 1) <= nco_data_real_pipe(c_axi_format_pipe_lat-2 downto 0);

        nco_data_sine_pipe(0) <= nco_data_sine;
        nco_data_sine_pipe(c_axi_format_pipe_lat-1 downto 1) <= nco_data_sine_pipe(c_axi_format_pipe_lat-2 downto 0);

        nco_data_imag_pipe(0) <= nco_data_imag;
        nco_data_imag_pipe(c_axi_format_pipe_lat-1 downto 1) <= nco_data_imag_pipe(c_axi_format_pipe_lat-2 downto 0);

        nco_data_valid_pipe(0) <= nco_data_valid;
        nco_data_valid_pipe(c_axi_format_pipe_lat-1 downto 1) <= nco_data_valid_pipe(c_axi_format_pipe_lat-2 downto 0);

        nco_hdr_en_pipe(0) <= nco_hdr_en;
        nco_hdr_en_pipe(c_axi_format_pipe_lat-1 downto 1) <= nco_hdr_en_pipe(c_axi_format_pipe_lat-2 downto 0);

        nco_data_en_pipe(0) <= nco_data_en;
        nco_data_en_pipe(c_axi_format_pipe_lat-1 downto 1) <= nco_data_en_pipe(c_axi_format_pipe_lat-2 downto 0);

        nco_trlr_en_pipe(0) <= nco_trlr_en;
        nco_trlr_en_pipe(c_axi_format_pipe_lat-1 downto 1) <= nco_trlr_en_pipe(c_axi_format_pipe_lat-2 downto 0);

        ------------------------------
        -- Formatting Stage 0
        ------------------------------
        if(nco_hdr_en='1' or nco_trlr_en='1') then
          nco_axi_data_fifo_rd_addr <= nco_axi_data_fifo_rd_addr + 1;
        end if;

        ------------------------------
        -- Formatting Stage c_axi_format_pipe_lat
        ------------------------------
        o_data_complex_axi_s.tvalid <= '0'; -- DEFAULT
        o_data_sinusoids_axi_s.tvalid <= '0'; -- DEFAULT
        if(nco_hdr_en_pipe(c_axi_format_pipe_lat-1)='1' or
           nco_data_en_pipe(c_axi_format_pipe_lat-1)='1' or
           nco_trlr_en_pipe(c_axi_format_pipe_lat-1)='1') then
          o_data_complex_axi_s.tvalid <= '1';
          o_data_sinusoids_axi_s.tvalid <= '1';
        end if;

        o_data_complex_axi_s.tstart <= '0'; --DEFAULT
        o_data_sinusoids_axi_s.tstart <= '0'; --DEFAULT
        if(nco_hdr_en_pipe(c_axi_format_pipe_lat-1)='1') then
          o_data_complex_axi_s.tstart <= '1';
          o_data_sinusoids_axi_s.tstart <= '1';
        end if;

        o_data_complex_axi_s.tlast <= '0'; --DEFAULT
        o_data_sinusoids_axi_s.tlast <= '0'; --DEFAULT
        if(nco_trlr_en_pipe(c_axi_format_pipe_lat-1)='1') then
          o_data_complex_axi_s.tlast <= '1';
          o_data_sinusoids_axi_s.tlast <= '1';
        end if;

        o_data_complex_axi_s.tdata <= (o_data_complex_axi_s.tdata'range=>'0'); -- DEFAULT 
        o_data_sinusoids_axi_s.tdata <= (o_data_sinusoids_axi_s.tdata'range=>'0'); -- DEFAULT 
        if(nco_hdr_en_pipe(c_axi_format_pipe_lat-1)='1' or nco_trlr_en_pipe(c_axi_format_pipe_lat-1)='1') then
          o_data_complex_axi_s.tdata <= nco_hdr_trlr_data;
          o_data_sinusoids_axi_s.tdata <= nco_hdr_trlr_data;
        elsif(nco_data_en_pipe(c_axi_format_pipe_lat-1)='1') then
          for nco in 0 to g_samples_wide-1 loop
            o_data_complex_axi_s.tdata(nco*2*g_bits_per_sample+(2*g_bits_per_sample)-1 downto nco*2*g_bits_per_sample+g_bits_per_sample) <= std_logic_vector(nco_data_real_pipe(c_axi_format_pipe_lat-1)(nco));
            o_data_complex_axi_s.tdata(nco*2*g_bits_per_sample+(g_bits_per_sample)-1   downto nco*2*g_bits_per_sample)                   <= std_logic_vector(nco_data_imag_pipe(c_axi_format_pipe_lat-1)(nco));
          end loop;
          for nco in 0 to g_samples_wide-1 loop
            o_data_sinusoids_axi_s.tdata(nco*2*g_bits_per_sample+(2*g_bits_per_sample)-1 downto nco*2*g_bits_per_sample+g_bits_per_sample) <= std_logic_vector(nco_data_cosine_pipe(c_axi_format_pipe_lat-1)(nco));
            o_data_sinusoids_axi_s.tdata(nco*2*g_bits_per_sample+(g_bits_per_sample)-1   downto nco*2*g_bits_per_sample)                   <= std_logic_vector(nco_data_sine_pipe(c_axi_format_pipe_lat-1)(nco));
          end loop;
        end if;

        -- When tvalid='1', the contents of the AXI-S message (tdata) is always valid so keep tkeep an tstrb asserted
        o_data_complex_axi_s.tstrb  <= (o_data_complex_axi_s.tstrb'range => '1');
        o_data_sinusoids_axi_s.tstrb  <= (o_data_sinusoids_axi_s.tstrb'range => '1');

        o_data_complex_axi_s.tkeep  <= (o_data_complex_axi_s.tkeep'range => '1');
        o_data_sinusoids_axi_s.tkeep  <= (o_data_sinusoids_axi_s.tkeep'range => '1');
        
        -- tid, tdest, tuser are unused in this implementation (?)
        o_data_complex_axi_s.tid    <= (o_data_complex_axi_s.tid'range => '0');
        o_data_sinusoids_axi_s.tid    <= (o_data_sinusoids_axi_s.tid'range => '0');

        o_data_complex_axi_s.tdest  <= (o_data_complex_axi_s.tdest'range => '0');
        o_data_sinusoids_axi_s.tdest  <= (o_data_sinusoids_axi_s.tdest'range => '0');

        o_data_complex_axi_s.tuser  <= (o_data_complex_axi_s.tuser'range => '0');
        o_data_sinusoids_axi_s.tuser  <= (o_data_sinusoids_axi_s.tuser'range => '0');
      end if;
    end if;
  end process;

end architecture;
