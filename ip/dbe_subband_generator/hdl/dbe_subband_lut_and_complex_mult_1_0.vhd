--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  dbe_iq_calibration_lut_1_0.vhd
-- Created by: Matthew Schiller
-- Created on: July 2nd, 2025
-- Description: Implements A loop up table to lookup coefficients
-- once the coefficients are acquired, multiplied the coefficients into the data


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

entity dbe_subband_lut_and_complex_mult_1_0 is
  generic(
    g_fft_size                  : integer := 8192;
    g_bits_per_sample           : integer := 18;
    g_bits_per_sample_coef      : integer range 1 to 32 := 18;
    g_samples_wide              : integer := 16;
    g_use_saturate              : std_logic_vector(1 downto 0) := "11"; -- 00 = zero out the g_footer_bit_for_saturated, "01" preserve the current bit but don't use the new saturatation data, "10" replace bit with new saturation data, "11" or the new saturation with the old saturation
    g_footer_bit_for_saturated  : integer := 15;
    g_use_external_header       : boolean := false;
    g_use_external_footer       : boolean := false

    );
  port(
    i_aximm_clock               : in std_logic;
    i_aximm_reset               : in std_logic;
    i_compi_avl_c_to_w          : in t_avl_mm_c_to_w;
    o_compi_avl_w_to_c          : out t_avl_mm_w_to_c;
    i_compq_avl_c_to_w          : in t_avl_mm_c_to_w;
    o_compq_avl_w_to_c          : out t_avl_mm_w_to_c;


    i_dsp_clk                   : in std_logic;
    i_dsp_reset                 : in std_logic;

    -- optionally latch in headers externally, useful when part of a larger pipeline for data
    i_header_external           : in std_logic_vector(g_samples_wide*2*g_bits_per_sample-1 downto 0);
    i_footer_external           : in std_logic_vector(g_samples_wide*2*g_bits_per_sample-1 downto 0);


    i_datain_axis               : in t_axi_s_c_to_w(tdata((g_samples_wide*2*g_bits_per_sample)-1 downto 0),tstrb(((g_samples_wide*2*g_bits_per_sample)/8)-1 downto 0),tkeep(((g_samples_wide*2*g_bits_per_sample)/8)-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
    o_datain_axis_tready        : out t_axi_s_w_to_c;
  
    o_dataout_axis              : out t_axi_s_c_to_w(tdata((g_samples_wide*2*g_bits_per_sample)-1 downto 0),tstrb(((g_samples_wide*2*g_bits_per_sample)/8)-1 downto 0),tkeep(((g_samples_wide*2*g_bits_per_sample)/8)-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
    i_dataout_axis_tready       : in t_axi_s_w_to_c
    
 
  );
end entity dbe_subband_lut_and_complex_mult_1_0;

architecture dbe_subband_lut_and_complex_mult_1_0_arch of dbe_subband_lut_and_complex_mult_1_0 is

signal avl_read_dataI_valid     : std_logic_vector(g_samples_wide-1 downto 0);
signal avl_read_dataQ_valid     : std_logic_vector(g_samples_wide-1 downto 0);
signal avlread_dataI            : slv_array(g_samples_wide-1 downto 0)(g_bits_per_sample_coef-1 downto 0);
signal avlread_dataQ            : slv_array(g_samples_wide-1 downto 0)(g_bits_per_sample_coef-1 downto 0);
constant c_samples_in_coef_ram  : integer := g_fft_size/g_samples_wide;
signal bandshape_inI            : signed_array(g_samples_wide-1 downto 0)(g_bits_per_sample-1 downto 0);
signal bandshape_inQ            : signed_array(g_samples_wide-1 downto 0)(g_bits_per_sample-1 downto 0);
signal bandshape_addr           : unsigned(f_log2_ceil(c_samples_in_coef_ram)-1 downto 0);
signal bandshape_addr_d1        : unsigned(f_log2_ceil(c_samples_in_coef_ram)-1 downto 0);
signal validated_input_valid    : std_logic;

signal input_dataI_d3           : signed_array(g_samples_wide-1 downto 0)(g_bits_per_sample-1 downto 0);
signal input_dataQ_d3           : signed_array(g_samples_wide-1 downto 0)(g_bits_per_sample-1 downto 0);
signal bandshape_rd_dataI_d1    : signed_array(g_samples_wide-1 downto 0)(g_bits_per_sample_coef-1 downto 0);
signal bandshape_rd_dataQ_d1    : signed_array(g_samples_wide-1 downto 0)(g_bits_per_sample_coef-1 downto 0);
signal input_data_valid_d3      : std_logic_vector(g_samples_wide-1 downto 0);

signal bandshape_roundI         : signed_array(g_samples_wide-1 downto 0)(g_bits_per_sample-1 downto 0);
signal bandshape_roundQ         : signed_array(g_samples_wide-1 downto 0)(g_bits_per_sample-1 downto 0);
signal bandshape_round_valid    : std_logic_vector(g_samples_wide-1 downto 0);
signal bandshape_saturated      : std_logic_vector(2*g_samples_wide-1 downto 0);

constant c_pipedelay            : integer := 14;
signal tlast_delay              : std_logic_vector(c_pipedelay-1 downto 0);
signal tstart_delay             : std_logic_vector(c_pipedelay-1 downto 0);
signal footer_selected          : std_logic_vector(g_samples_wide*2*g_bits_per_sample-1 downto 0);
signal header_selected          : std_logic_vector(g_samples_wide*2*g_bits_per_sample-1 downto 0);
signal footer_store             : std_logic_vector(g_samples_wide*2*g_bits_per_sample-1 downto 0);
signal header_store             : std_logic_vector(g_samples_wide*2*g_bits_per_sample-1 downto 0);



begin

o_datain_axis_tready    <= i_dataout_axis_tready;

validated_input_valid   <= i_datain_axis.tvalid and i_dataout_axis_tready.tready;


mux_avl_readdata_proc : process(i_aximm_clock)
begin
  if rising_edge(i_aximm_clock) then
    o_compI_avl_w_to_c.waitrequest                 <= '0';
    o_compQ_avl_w_to_c.waitrequest                 <= '0';
    o_compI_avl_w_to_c.readdatavalid               <= '0';
    o_compQ_avl_w_to_c.readdatavalid               <= '0';
    for idx in 0 to g_samples_wide-1 loop
      if avl_read_dataI_valid(idx)='1' then
        o_compI_avl_w_to_c.readdatavalid           <= '1';
        o_compI_avl_w_to_c.readdata(g_bits_per_sample_coef-1 downto 0)   <= avlread_dataI(idx);
      end if;
      if avl_read_dataQ_valid(idx)='1' then
        o_compQ_avl_w_to_c.readdatavalid           <= '1';
        o_compQ_avl_w_to_c.readdata(g_bits_per_sample_coef-1 downto 0)   <= avlread_dataQ(idx);
      end if;
    end loop;
  end if;
end process mux_avl_readdata_proc;

iq_coef_gen : for idx in 0 to (g_samples_wide-1) generate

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

signal input_data_valid_p1      : std_logic;
signal input_data_valid         : std_logic;
signal input_data_valid_d1      : std_logic;
signal input_data_valid_d2      : std_logic;

signal bandshape_rd_dataI       : signed(g_bits_per_sample_coef-1 downto 0);
signal bandshape_rd_dataQ       : signed(g_bits_per_sample_coef-1 downto 0);

--signal bandshape_rd_dataI_d2    : signed(17 downto 0);
--signal bandshape_rd_dataQ_d2    : signed(17 downto 0);
signal bandshape_cmult_outI     : signed(g_bits_per_sample+g_bits_per_sample_coef downto 0);
signal bandshape_cmult_outQ     : signed(g_bits_per_sample+g_bits_per_sample_coef downto 0);
signal bandshape_cmult_out_valid: std_logic;


begin


  ram_avlI_wren <=  '1' when i_compI_avl_c_to_w.avl_write='1' and  i_compI_avl_c_to_w.address(f_log2_ceil(c_samples_in_coef_ram)+1+f_log2_ceil(g_samples_wide) downto f_log2_ceil(c_samples_in_coef_ram)+2)=idx else
                    '0';
  ram_avlI_rden <=  '1' when i_compI_avl_c_to_w.avl_read='1' and  i_compI_avl_c_to_w.address(f_log2_ceil(c_samples_in_coef_ram)+1+f_log2_ceil(g_samples_wide) downto f_log2_ceil(c_samples_in_coef_ram)+2)=idx else
                    '0';                  
  ram_avlQ_wren <=  '1' when i_compQ_avl_c_to_w.avl_write='1' and  i_compQ_avl_c_to_w.address(f_log2_ceil(c_samples_in_coef_ram)+1+f_log2_ceil(g_samples_wide) downto f_log2_ceil(c_samples_in_coef_ram)+2)=idx else
                    '0';
  ram_avlQ_rden <=  '1' when i_compQ_avl_c_to_w.avl_read='1' and  i_compQ_avl_c_to_w.address(f_log2_ceil(c_samples_in_coef_ram)+1+f_log2_ceil(g_samples_wide) downto f_log2_ceil(c_samples_in_coef_ram)+2)=idx else
                    '0';                  
  
  read_avl_proc : process (i_aximm_clock)
  begin
    if rising_edge(i_aximm_clock) then
      ram_avlI_rden_d1           <= ram_avlI_rden;
      ram_avlI_rden_d2           <= ram_avlI_rden_d1;
      avl_read_dataI_valid(idx)  <= ram_avlI_rden_d2;
      ram_avlQ_rden_d1           <= ram_avlQ_rden;
      ram_avlQ_rden_d2           <= ram_avlQ_rden_d1;
      avl_read_dataQ_valid(idx)  <= ram_avlQ_rden_d2;
    end if;
  end process read_avl_proc;
      
  bandshape_ramI_inst : entity siriushdl.dual_port_memory_1_0
    generic map(
      g_data_width               => g_bits_per_sample_coef,
      g_size                     => c_samples_in_coef_ram,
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
      i_clkA                   => i_aximm_clock,
      i_resetA                 => i_aximm_reset,
      i_byte_write_enable_clkA => (others => '1'),
      i_write_enable_clkA      => ram_avlI_wren,
      i_address_clkA           => i_compI_avl_c_to_w.address(f_log2_ceil(c_samples_in_coef_ram)+1 downto 2),
      i_wr_data_clkA           => i_compI_avl_c_to_w.writedata(g_bits_per_sample_coef-1 downto 0),
      o_rd_data_clkA           => avlread_dataI(idx),
      i_clkB                   => i_dsp_clk,
      i_resetB                 => i_dsp_reset,
      i_byte_write_enable_clkB => (others => '1'),
      i_write_enable_clkB      => '0',
      i_address_clkB           => bandshape_addr_d1,
      i_wr_data_clkB           => (others => '0'),
      signed(o_rd_data_clkB)   => bandshape_rd_dataI
    );
    bandshape_ramQ_inst : entity siriushdl.dual_port_memory_1_0
    generic map(
      g_data_width               => g_bits_per_sample_coef,
      g_size                     => c_samples_in_coef_ram,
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
      i_clkA                   => i_aximm_clock,
      i_resetA                 => i_aximm_reset,
      i_byte_write_enable_clkA => (others => '1'),
      i_write_enable_clkA      => ram_avlQ_wren,
      i_address_clkA           => i_compQ_avl_c_to_w.address(f_log2_ceil(c_samples_in_coef_ram)+1 downto 2),
      i_wr_data_clkA           => i_compQ_avl_c_to_w.writedata(g_bits_per_sample_coef-1 downto 0),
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
        bandshape_inI(idx)  <= signed(i_datain_axis.tdata(idx*(2*g_bits_per_sample)+(g_bits_per_sample*2)-1 downto idx*(2*g_bits_per_sample) + g_bits_per_sample));
        bandshape_inQ(idx)  <= signed(i_datain_axis.tdata(idx*(2*g_bits_per_sample)+(g_bits_per_sample)-1 downto idx*(2*g_bits_per_sample)));
        -- mask out the tstart and tlast word as those need to be pipelined through to form the output message, which will happen outside of the generate.
        input_data_valid_p1 <= validated_input_valid and not(i_datain_axis.tstart) and not(i_datain_axis.tlast);
        if i_datain_axis.tstart='1' and validated_input_valid='1' then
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
        input_data_valid_d3(idx) <= input_data_valid_d2;
        bandshape_rd_dataI_d1(idx) <= bandshape_rd_dataI;
        bandshape_rd_dataQ_d1(idx) <= bandshape_rd_dataQ;
        --andshape_rd_dataI_d2 <= bandshape_rd_dataI_d1;
        --bandshape_rd_dataQ_d2 <= bandshape_rd_dataQ_d1;        
        input_dataI_d3(idx) <= input_dataI_d2;
        input_dataQ_d3(idx) <= input_dataQ_d2;

      end if;
    end process input_data_proc;

    bandshape_cmult_inst : entity siriushdl.math_complex_mult_1_0
      generic map(
        g_is_xilinx    => false,
        g_inputA_width => g_bits_per_sample,
        g_inputB_width => g_bits_per_sample_coef,
        g_conjB        => false,
        g_pipe_width   => 1
      )
      port map(
        i_clk        => i_dsp_clk,
        i_dataA_real => input_dataI_d3(idx),
        i_dataA_imag => input_dataQ_d3(idx),
        i_dataB_real => bandshape_rd_dataI_d1(idx),
        i_dataB_imag => bandshape_rd_dataQ_d1(idx),
        i_data_valid => input_data_valid_d3(idx),
        i_pipe       => "0",
        o_data_real  => bandshape_cmult_outI,
        o_data_imag  => bandshape_cmult_outQ,
        o_data_valid => bandshape_cmult_out_valid,
        o_pipe       => open
      );

    bandshape_roundsat_instI : entity siriushdl.math_round_sat_1_0
      generic map(
          g_input_int_width   => g_bits_per_sample+1,
          g_input_frac_width  => g_bits_per_sample_coef-1,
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
          o_data      => bandshape_roundI(idx), 
          o_pipe(0)   => bandshape_round_valid(idx),
          o_saturated => bandshape_saturated(idx)
      );
      
    bandshape_roundsat_instQ : entity siriushdl.math_round_sat_1_0
      generic map(
        g_input_int_width   => g_bits_per_sample+1,
        g_input_frac_width  => g_bits_per_sample_coef-1,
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
        o_data      => bandshape_roundQ(idx), 
        o_pipe      => open,
        o_saturated => bandshape_saturated(idx+g_samples_wide)
      );

end generate iq_coef_gen;


header_selected <= i_header_external when g_use_external_header else header_store;
footer_selected <= i_footer_external when g_use_external_footer else footer_store;



tstart_tlast_delay : process (i_dsp_clk)
variable bandshape_sat_latch : std_logic;
begin
  if rising_edge(i_dsp_clk) then
    tstart_delay          <= tstart_delay(tstart_delay'length-2 downto 0) & (i_datain_axis.tstart and validated_input_valid);
    tlast_delay           <= tlast_delay(tlast_delay'length-2 downto 0) & (i_datain_axis.tlast and validated_input_valid);
    o_dataout_axis.tvalid <= bandshape_round_valid(0) or tstart_delay(tstart_delay'length-1) or tlast_delay(tlast_delay'length-1);
    o_dataout_axis.tlast  <= tlast_delay(tlast_delay'length-1);
    o_dataout_axis.tstart <= tstart_delay(tstart_delay'length-1);
    o_dataout_axis.tdest  <= (others => '0');
    o_dataout_axis.tid    <= (others => '0');
    o_dataout_axis.tkeep  <= (others => '1');
    o_dataout_axis.tstrb  <= (others => '1');
    o_dataout_axis.tuser  <= (others => '0');

    if i_datain_axis.tstart='1' and validated_input_valid='1' then
      header_store        <= i_datain_axis.tdata;
    end if;
    if i_datain_axis.tlast='1' and validated_input_valid='1' then
      footer_store        <= i_datain_axis.tdata;
    end if;

    if bandshape_round_valid(0)='1' then
      for idx in g_samples_wide-1 downto 0 loop
        o_dataout_axis.tdata(idx*(2*g_bits_per_sample)+(g_bits_per_sample*2)-1 downto idx*(2*g_bits_per_sample) + g_bits_per_sample) <= std_logic_vector(bandshape_roundI(idx));
        o_dataout_axis.tdata(idx*(2*g_bits_per_sample)+(g_bits_per_sample)-1 downto idx*(2*g_bits_per_sample))                       <= std_logic_vector(bandshape_roundQ(idx));
      end loop;
    end if;

    if tstart_delay(tstart_delay'length-1)='1' then
      o_dataout_axis.tdata  <= header_selected;
    end if;

    for idx in 0 to bandshape_saturated'length-1 loop
      if bandshape_saturated(idx)= '1' and tlast_delay(tlast_delay'length-1)='0' and tstart_delay(tstart_delay'length-1)='0' then
        bandshape_sat_latch := '1';
      end if;
    end loop;


    if tlast_delay(tlast_delay'length-1)='1' then
      o_dataout_axis.tdata                              <= footer_selected;
      case g_use_saturate is
        when "00" =>
          -- zero out the current bit but don't use the new saturated bit
          o_dataout_axis.tdata(g_footer_bit_for_saturated)  <= '0';
        when "01" =>
          -- preserve the current bit but don't use the new saturate bit
          null;
        when "10" =>
          -- replace the current bit with the new saturated bit
          o_dataout_axis.tdata(g_footer_bit_for_saturated)  <= bandshape_sat_latch;
          bandshape_sat_latch   := '0'; -- reset for the next word
        when others =>
          -- preseve the current bit and use the new saturated bit
          o_dataout_axis.tdata(g_footer_bit_for_saturated)  <= bandshape_sat_latch or footer_selected(g_footer_bit_for_saturated);
          bandshape_sat_latch   := '0'; -- reset for the next word
      end case;
    end if;
    if i_dsp_reset='1' then
      bandshape_sat_latch := '0';
    end if;
  end if;
end process tstart_tlast_delay;



end architecture dbe_subband_lut_and_complex_mult_1_0_arch;
