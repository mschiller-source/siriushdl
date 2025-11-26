--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:   math_fft_pipe_1_0 (Submodule of math_fft_wb)
-- Created by: Matthew Schiller
-- Created on: October 29, 2025
-- Description: This is a wrapper for all the pipe stages of the parrell fft.


--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.math_real.all;
library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;
use siriushdl.math_fft_pkg_1_0.all;


entity math_fft_bitrevorder_1_0 is
  generic(
    g_fftsize         : integer;
    g_wb_factor       : integer;
    g_data_out_width  : integer
  );
  port(
    i_clk             : in std_logic;
    i_reset           : in std_logic;

    i_datainI         : in signed_array(2*g_wb_factor-1 downto 0)(g_data_out_width-1 downto 0);
    i_datainQ         : in signed_array(2*g_wb_factor-1 downto 0)(g_data_out_width-1 downto 0);
    i_datain_valid    : in std_logic;
    i_datain_start    : in std_logic;
    i_datain_last     : in std_logic;

    o_dataI           : out signed_array(2*g_wb_factor-1 downto 0)(g_data_out_width-1 downto 0);
    o_dataQ           : out signed_array(2*g_wb_factor-1 downto 0)(g_data_out_width-1 downto 0);
    o_data_valid      : out std_logic;
    o_data_start      : out std_logic;
    o_data_last       : out std_logic



  );
end entity math_fft_bitrevorder_1_0;

architecture math_fft_bitrevorder_1_0_arch of math_fft_bitrevorder_1_0 is
constant c_num_fft_samples_log2 : integer := g_fftsize - f_log2_ceil(g_wb_factor*2);
constant c_ram_depth_log2       : integer := c_num_fft_samples_log2+1; -- 1 extra bit for ping pong.
signal bitrev_ram_write_addr    : unsigned(c_ram_depth_log2-1 downto 0);
signal bitrev_ram_wren          : std_logic;
signal data_to_bitrevramI       : signed_array(2*g_wb_factor-1 downto 0)(g_data_out_width-1 downto 0);
signal data_to_bitrevramQ       : signed_array(2*g_wb_factor-1 downto 0)(g_data_out_width-1 downto 0);
signal bitrev_write_complete    : std_logic; 
signal bitrev_ram_read_addr     : unsigned(c_ram_depth_log2-1 downto 0);
constant c_bitrev_ram_pipe_delay  : integer := 4;
signal bitrev_ram_read_pipe       : std_logic_vector(c_bitrev_ram_pipe_delay-1 downto 0);
signal bitrev_ram_read_start_pipe : std_logic_vector(c_bitrev_ram_pipe_delay-1 downto 0);
signal bitrev_ram_read_last_pipe  : std_logic_vector(c_bitrev_ram_pipe_delay-1 downto 0);
type t_read_bit_rev_state is (idle,reading);
signal read_bit_rev_state         : t_read_bit_rev_state;
begin
  
  
  -- There are two steps to fixing the bit order we need to bitrevorder the channels coming out of terminal_<I,Q>_out, and then we need to write the data into a ram so we can bitrevorder read the data out of ram
  bitrev_ram_write_proc : process (i_clk)
  variable ram_write_base_addr      : unsigned(c_num_fft_samples_log2-1 downto 0); -- we generate the base address as a simple counter of the correct length, and then bit rev it before sending it to the ram. 
  variable ram_ping_ping            : std_logic;
  begin
    if rising_edge(i_clk) then
      for pidx in 0 to (g_wb_factor*2-1) loop
        data_to_bitrevramI(pidx)  <= i_datainI(flip(pidx,f_log2_ceil(g_wb_factor*2)));
        data_to_bitrevramQ(pidx)  <= i_datainQ(flip(pidx,f_log2_ceil(g_wb_factor*2)));
      end loop; 
      bitrev_ram_wren             <= '0';
      bitrev_write_complete       <= '0';
      if i_datain_valid='1' then
        if i_datain_start='1' then
          ram_write_base_addr     := to_unsigned(0,ram_write_base_addr'length);
        else
          ram_write_base_addr     := ram_write_base_addr + 1;
        end if;
        bitrev_ram_write_addr     <= ram_ping_ping & flip(ram_write_base_addr);
        bitrev_ram_wren           <= '1';
        if i_datain_last='1' then
          ram_ping_ping           := not ram_ping_ping;
          bitrev_write_complete   <= '1';
			 /* synthesis translate_off */
          assert ram_write_base_addr = (2**c_num_fft_samples_log2)-1 report "incoming end at improper data cell bitrevorder_gen ram_write_base_addr = " & integer'image(to_integer(ram_write_base_addr)) severity failure;
			 /* synthesis translate_on */
        end if;
      end if;
      if i_reset='1' then
        ram_ping_ping             := '0';
      end if;        
    end if;
  end process bitrev_ram_write_proc;
  bitrev_ramgen : for pidx in 0 to (g_wb_factor*2)-1 generate
    bitrevramI : entity work.dual_port_memory_1_0
      generic map(
        g_data_width               => g_data_out_width,
        g_size                     => 2**c_ram_depth_log2,
        g_reg_inputs_clka          => true,
        g_reg_outputs_clka         => true,
        g_reg_inputs_clkb          => true,
        g_reg_outputs_clkb         => true,
        g_with_byte_enable         => false,
        g_addr_conflict_resolution => "dont_care",
        g_init_file                => "",
        g_dual_clock               => false,
        g_fail_if_file_not_found   => false
      )
      port map(
        i_clkA                   => i_clk,
        i_resetA                 => i_reset,
        i_byte_write_enable_clkA => (others => bitrev_ram_wren),
        i_write_enable_clkA      => bitrev_ram_wren,
        i_address_clkA           => bitrev_ram_write_addr,
        i_wr_data_clkA           => std_logic_vector(data_to_bitrevramI(pidx)),
        o_rd_data_clkA           => open,
        i_clkB                   => i_clk,  -- B port is read only, this is a simple dual port.
        i_resetB                 => i_reset,
        i_byte_write_enable_clkB => (others => '0'),
        i_write_enable_clkB      => '0',
        i_address_clkB           => bitrev_ram_read_addr,
        i_wr_data_clkB           => (others => '0'),
        signed(o_rd_data_clkB)   => o_dataI(pidx)
      );

    bitrevramQ : entity work.dual_port_memory_1_0
      generic map(
        g_data_width               => g_data_out_width,
        g_size                     => 2**c_ram_depth_log2,
        g_reg_inputs_clka          => true,
        g_reg_outputs_clka         => true,
        g_reg_inputs_clkb          => true,
        g_reg_outputs_clkb         => true,
        g_with_byte_enable         => false,
        g_addr_conflict_resolution => "dont_care",
        g_init_file                => "",
        g_dual_clock               => false,
        g_fail_if_file_not_found   => false
      )
      port map(
        i_clkA                   => i_clk,
        i_resetA                 => i_reset,
        i_byte_write_enable_clkA => (others => bitrev_ram_wren),
        i_write_enable_clkA      => bitrev_ram_wren,
        i_address_clkA           => bitrev_ram_write_addr,
        i_wr_data_clkA           => std_logic_vector(data_to_bitrevramQ(pidx)),
        o_rd_data_clkA           => open,
        i_clkB                   => i_clk,
        i_resetB                 => i_reset,
        i_byte_write_enable_clkB => (others => '0'),
        i_write_enable_clkB      => '0',
        i_address_clkB           => bitrev_ram_read_addr,
        i_wr_data_clkB           => (others => '0'),
        signed(o_rd_data_clkB)   => o_dataQ(pidx)
      );
  end generate bitrev_ramgen;

  read_bitrev_ram : process (i_clk)
  variable available_fft_cnt  : integer range 0 to 3;
  variable ping_pong          : std_logic;
  begin
    if rising_edge(i_clk) then
      if bitrev_write_complete='1' then
        available_fft_cnt := available_fft_cnt+1;
      end if;
      bitrev_ram_read_pipe        <= bitrev_ram_read_pipe(bitrev_ram_read_pipe'length-2 downto 0) & '0';
      bitrev_ram_read_start_pipe  <= bitrev_ram_read_start_pipe(bitrev_ram_read_start_pipe'length-2 downto 0) & '0';
      bitrev_ram_read_last_pipe   <= bitrev_ram_read_last_pipe(bitrev_ram_read_last_pipe'length-2 downto 0) & '0';
      case read_bit_rev_state is
        when idle =>
          assert available_fft_cnt<=1 report "Possible overflow of the bitrevram!" severity failure;
          if available_fft_cnt>=1 then
            bitrev_ram_read_addr          <= ping_pong & to_unsigned(0,bitrev_ram_read_addr'length-1);
            bitrev_ram_read_pipe(0)       <= '1';
            bitrev_ram_read_start_pipe(0) <= '1';
            read_bit_rev_state            <= reading;    
          end if;
        when reading =>
          bitrev_ram_read_addr            <= bitrev_ram_read_addr + 1;
          bitrev_ram_read_pipe(0)         <= '1';
          if bitrev_ram_read_addr(bitrev_ram_read_addr'length-2 downto 0) =  ((2**c_num_fft_samples_log2)-2) then
            bitrev_ram_read_last_pipe(0)  <= '1';
            read_bit_rev_state            <= idle;
            ping_pong                     := not ping_pong;
            available_fft_cnt             := available_fft_cnt-1;
          end if;
      end case;

      if i_reset = '1' then
        read_bit_rev_state                <= idle;
        ping_pong                         := '0';
        bitrev_ram_read_pipe(0)           <= '0';
        available_fft_cnt                 := 0;
      end if;
    end if;
  end process read_bitrev_ram;


  o_data_valid <= bitrev_ram_read_pipe(bitrev_ram_read_pipe'length-1);
  o_data_start <= bitrev_ram_read_start_pipe(bitrev_ram_read_start_pipe'length-1);
  o_data_last  <= bitrev_ram_read_last_pipe(bitrev_ram_read_last_pipe'length-1);

  
end architecture math_fft_bitrevorder_1_0_arch;

