-- vsg_off
--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:   math_fft_output_reorder_1_0 (Submodule of math_fft_wb)
-- Created by: Matthew Schiller
-- Created on: November 6, 2025
-- Description:
-- The underlying FFT block will do FFTShift and Bitreverse indexing on the output
-- But the output in that mode becomes N words with cell indexing like this (32 cell FFT, g_wb_factor=4 shown but comparable for other sizes)
-- FFTOutput order
-- W0 = F00,F01,F02,F03,F04,F05,F06,F07
-- W1 = F08,F09,F10,F11,F12,F13,F14,F15
-- W2 = F16,F17,F18,F19,F20,F21,F22,F23
-- W3 = F24,F25,F26,F27,F28,F29,F30,F31

-- Desired OutputOrder
-- The ngVLA DBE wants this data to be
-- (or more accurate, g_wb_factor=16 and 8192 fft, which extends this pattern)
-- W0 = F00,F04,F08,F12,F16,F20,F24,F28
-- W1 = F01,F05,F09,F13,F17,F21,F25,F29
-- W2 = F02,F06,F10,F14,F18,F22,F26,F30
-- W3 = F03,F07,F11,F15,F19,F23,F27,F31

-- Because of the data arrival order, we need to add another ram storage stage
-- effectively data needs to written from each word into one of N (g)

-- Because the input and output are both g_wb_factor wide we know that we need g_wb_factor seperate rams.
-- But analysing the pattern all the initial data to output starts at W0.
-- Analysing this more we see that we need each succesive word to change the ram it's written into, but that means if we pipeline the other word, they too can be written!
-- So if we look at what we want to write into the rams we could write data in the following order:
-- Ram0
--      F00 F08 F16 F24 F04 F12 F20 F28 
-- Ram1
--          F01 F09 F17 F25 F05 F13 F21 F29
-- Ram2
--              F02 F10 F18 F26 F06 F14 F22 F30
-- Ram3
--                  F03 F11 F19 F27 F07 F15 F23 F31
--
-- This can then be read in the required order once the entire FFT is written
-- addres 0,2,4,8,1,3,5,7 for g_wb_factor =4 and fftsize=32
-- The case for g_wb_factor=16 and fftsize=8192 is comparable.
-- The Write address starts at 0, increments by g_wb_factor*2 until looping at fftsize/g_wb_factor.  when this occrs the base address is incremented by 1
-- Therefor an address pattern might be:
-- 0	32	64	96	128	160	192	224	256	288	320	352	384	416	448	480	1	33	65	97
-- when the address finally reaches 511 the fft should be done writing.


-- On the output of the wb_Fft we need to mask out any sample that has sync='1' and val='1'
-- However that will initialize our counters to help us packetize the output data
-- a packet start is either the first sample after sync='1' and val='1' or the place where the counters are 0.
-- We will have a pipe delay on the wb_out data such that we can read the meta fifo at the start of a packet
-- This read of the meta fifo will allow us to properly timestamp the output data.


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
use siriushdl.dbe_subband_generator_pkg_1_0.all;

entity math_fft_output_reorder_1_0 is
  generic (
    g_fftsize                 : integer := 14;    -- Max FFT size implemented at this stage
    g_output_width            : integer := 18;
    g_wb_factor               : integer := 16      -- Number of parallel inputs
  );
  port (
    i_in_clk                  : in  std_logic;
    i_in_reset                : in  std_logic;
    
    i_datainI                 : in signed_array(g_wb_factor-1 downto 0)(g_output_width-1 downto 0);
    i_datainQ                 : in signed_array(g_wb_factor-1 downto 0)(g_output_width-1 downto 0);
    i_datain_en               : in std_logic;
    i_datain_start            : in std_logic;
    i_datain_last             : in std_logic;


    o_dataI                   : out signed_array(g_wb_factor-1 downto 0)(g_output_width-1 downto 0);
    o_dataQ                   : out signed_array(g_wb_factor-1 downto 0)(g_output_width-1 downto 0);
    o_data_en                 : out std_logic;
    o_data_start              : out std_logic;
    o_data_last               : out std_logic;

    o_fifo_error              : out std_logic_vector(4 downto 0)
  );
end entity math_fft_output_reorder_1_0;

architecture math_fft_output_reorder_1_0_arch of math_fft_output_reorder_1_0 is

constant c_ram_wr_address_bits          : integer := g_fftsize-f_log2_ceil(g_wb_factor); -- actual ram 1 bit wider to allow for ping/pong.
constant c_fft_size                     : integer := 2**g_fftsize;    
type t_fft_data           is array (g_wb_factor-1 downto 0) of signed(g_output_width-1 downto 0);
type ram_shift_delay_type is array (g_wb_factor downto 0)  of t_fft_data;
signal ram_shift_arrayI                 : ram_shift_delay_type;
signal ram_shift_arrayQ                 : ram_shift_delay_type;
signal data_to_ramI                     : t_fft_data;
signal data_to_ramQ                     : t_fft_data;
signal ram_rd_dataI                     : signed_array(g_wb_factor-1 downto 0)(g_output_width-1 downto 0);
signal ram_rd_dataQ                     : signed_array(g_wb_factor-1 downto 0)(g_output_width-1 downto 0);
signal valid_data_d1                    : std_logic;
signal ram_write_en                     : std_logic_vector(g_wb_factor-1 downto 0);
signal ram_wr_address                   : unsigned_array(g_wb_factor-1 downto 0)(c_ram_wr_address_bits downto 0);
signal ram_rd_address                   : unsigned(c_ram_wr_address_bits downto 0);
signal ping_pong                        : std_logic;
signal ping_pong_d                      : std_logic_vector(7 downto 0);
signal fft_out_ro_cnt                   : unsigned(f_log2_ceil(c_fft_size/g_wb_factor) downto 0);
signal fft_out_cnt                      : unsigned(f_log2_ceil(c_fft_size/g_wb_factor) downto 0);
--signal first_start_after_sync           : std_logic;
signal clear_pipeline                   : std_logic;

signal packet_start                     : std_logic;
signal packet_end                       : std_logic;
signal packet_data_valid                : std_logic;

signal ping_pong_rd                     : std_logic;
signal packet_start_d1                  : std_logic;
signal packet_end_d1                    : std_logic;
signal packet_data_valid_d1             : std_logic;
signal packet_start_d2                  : std_logic;
signal packet_end_d2                    : std_logic;
signal packet_data_valid_d2             : std_logic;
signal packet_start_d3                  : std_logic;
signal packet_end_d3                    : std_logic;
signal packet_data_valid_d3             : std_logic;
signal tready_int                       : std_logic;

constant c_out_data_width               : integer := g_output_width*2*g_wb_factor;
constant c_out_tstrb_tkeep_length       : integer := integer(ceil(real(c_out_data_width)/8.0)); -- this might not be correct if c_data_length isn't a multiple of 8... think before changing c_data_length....


signal data_to_axis_buffer              : t_axi_s_c_to_w(tdata(c_out_data_width-1 downto 0),tstrb(c_out_tstrb_tkeep_length-1 downto 0),tkeep(c_out_tstrb_tkeep_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal data_from_axis_buffer            : t_axi_s_c_to_w(tdata(c_out_data_width-1 downto 0),tstrb(c_out_tstrb_tkeep_length-1 downto 0),tkeep(c_out_tstrb_tkeep_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal tready_to_axis_buffer            : t_axi_s_w_to_c;

signal wb_fft_in_re_arr                 : signed_array(g_wb_factor-1 downto 0)(g_output_width-1 downto 0);
signal wb_fft_in_im_arr                 : signed_array(g_wb_factor-1 downto 0)(g_output_width-1 downto 0);


begin
-- This logic will not work for scenarios where the FFT size is too small vs the g_wb_factor
-- take an example where g_wb_factor=16, but the fftsize is only 64
-- 00 04 08 12 16 ... 
-- 01 05 09 13 ...
-- 02 06 10 14
-- 03 07 11 15

-- The problem is that to get all 16 values we need to put in parallel, we actually have to look across 4 of the inputs
-- Because we use a shift register to distribute data across the parallel rams, this means we have a minimum fftsize vs the g_wb_factor
-- basically g_wb_factor^2
assert g_fftsize>=(f_log2_ceil(g_wb_factor)+f_log2_ceil(g_wb_factor)) report "math_fft_output_reorder_1_0: Can not do output reoder when fft is small" severity failure;
tdata_proc : process(i_datainI,i_datainQ,data_from_axis_buffer)
variable temp_dword : std_logic_vector((g_output_width*2)-1 downto 0);
begin
  for idx in 0 to (g_wb_factor-1) loop
    temp_dword                          := std_logic_vector(i_datainI(idx)) & std_logic_vector(i_datainQ(idx)); 
    data_to_axis_buffer.tdata(((temp_dword'length)*(idx+1))-1 downto (temp_dword'length)*(idx)) <= temp_dword;

    temp_dword                          := data_from_axis_buffer.tdata(((temp_dword'length)*(idx+1))-1 downto (temp_dword'length)*(idx));
    wb_fft_in_re_arr(idx)               <= signed(temp_dword(g_output_width*2-1 downto g_output_width));
    wb_fft_in_im_arr(idx)               <= signed(temp_dword(g_output_width-1 downto 0));

  end loop;
end process tdata_proc;

data_to_axis_buffer.tstart  <= i_datain_start;
data_to_axis_buffer.tlast   <= i_datain_last;
data_to_axis_buffer.tvalid  <= i_datain_en;
data_to_axis_buffer.tdest   <= (others => '0');
data_to_axis_buffer.tid     <= (others => '0');
data_to_axis_buffer.tuser   <= (others => '0');
data_to_axis_buffer.tkeep   <= (others => '1');
data_to_axis_buffer.tstrb   <= (others => '1');


axis_buffer_1_0_inst : entity work.axis_buffer_1_0
  generic map(
    g_data_buffsize           => maximum(128,g_wb_factor*4),
    g_meta_buffsize           => 16,
    g_data_almost_full_thresh => 32,
    g_meta_almost_full_thresh => 8,
    g_axi_mode_input          => false,
    g_axi_mode_output         => true,
    g_tstart_exists           => true,
    g_packet_mode             => false,
    g_max_packet_size         => c_fft_size,
    g_use_meta_fifo           => true,
    g_use_tid                 => false,
    g_use_tuser               => false,
    g_use_tdest               => false,
    g_async_fifo              => false
  )
  port map(
    i_axis_wclk     => i_in_clk,
    i_axis_wreset   => i_in_reset,
    i_w00_axis      => data_to_axis_buffer,
    o_w00_axis      => open,
    o_meta_fifo_ovf => o_fifo_error(0),
    o_data_fifo_ovf => o_fifo_error(1),
    i_axis_cclk     => i_in_clk,
    i_axis_creset   => i_in_reset,
    o_c00_axis      => data_from_axis_buffer,
    i_c00_axis      => tready_to_axis_buffer,
    o_out_fifo_ovf  => o_fifo_error(2),
    o_data_fifo_uf  => o_fifo_error(3),
    o_meta_fifo_uf  => o_fifo_error(4),
    i_read_packet   => '1'
  );

tready_int <= not(clear_pipeline);
tready_to_axis_buffer.tready <= tready_int;
fft_ram_write_proc : process (i_in_clk)
variable dfromidx         : unsigned(f_log2_ceil(g_wb_factor)-1 downto 0);
variable delayed_ram_muxI : t_fft_data;
variable delayed_ram_muxQ : t_fft_data;
constant c_cycle_offset   : integer := (c_fft_size/g_wb_factor)/g_wb_factor;
begin
  if rising_edge(i_in_clk) then

    valid_data_d1       <= '0';

    if data_from_axis_buffer.tvalid='1' and tready_int='1' then
      -- it's valid data and not syncing
      --first_start_after_sync    <= '1';
      valid_data_d1             <= '1';
      if data_from_axis_buffer.tlast='1' then
        --fft_out_ro_cnt  <= to_unsigned(0, fft_out_ro_cnt'length);
        fft_out_ro_cnt          <= fft_out_ro_cnt + 1;
        --first_start_after_sync  <= '0'; -- reset this to be sure we get 0th cell out.
        clear_pipeline          <= '1'; -- this might not be needed if more data arrives immediately, but for logic simplicity we will enforce a g_wb_factor break between ffts.
        ping_pong               <= not ping_pong; -- even though we flip this here, it won't take effect until fft_out_ro_cnt==0.
      else
        --if first_start_after_sync='1' then
          -- if this is
          if data_from_axis_buffer.tstart='0' then
            fft_out_ro_cnt        <= fft_out_ro_cnt + 1;
          else
            fft_out_ro_cnt    <= to_unsigned(0,fft_out_ro_cnt'length);
          end if;
        --end if;
      end if;
      
      
    end if;

    if clear_pipeline='1' then
      fft_out_ro_cnt    <= fft_out_ro_cnt + 1;
      if fft_out_ro_cnt=((c_fft_size/g_wb_factor)+g_wb_factor-1) then
        clear_pipeline  <= '0';
        fft_out_ro_cnt  <= (others => '0');
      end if;
    end if;

    -- fill the first state of the ram_shift_array
    for idx in 0 to g_wb_factor-1 loop
      ram_shift_arrayI(0)(idx) <= signed(wb_fft_in_re_arr(idx)(g_output_width-1 downto 0));
      ram_shift_arrayQ(0)(idx) <= signed(wb_fft_in_im_arr(idx)(g_output_width-1 downto 0));
    end loop;
    -- create a pipelined version of that giving access to g_wb_factor pipeline stages
    ram_shift_arrayI(g_wb_factor downto 1) <= ram_shift_arrayI(g_wb_factor-1 downto 0);
    ram_shift_arrayQ(g_wb_factor downto 1) <= ram_shift_arrayQ(g_wb_factor-1 downto 0);

    for idx in 0 to g_wb_factor-1 loop
      dfromidx            := fft_out_ro_cnt(f_log2_ceil(g_wb_factor)-1 downto 0) - idx;  -- should automatically do a mod, since dfromidx is defined as ceil_log2(g_wb_factor)-1 downto 0 wide
      --if(valid_data_d1='1' or unsigned(ram_write_en(g_wb_factor-2 downto 0))>0) and fft_out_ro_cnt>=510 then
      --  report "fft_out_ro_cnt=0x" & to_hstring(fft_out_ro_cnt) & "Grabbing data from idx=" & integer'image(idx) & " dfromidx=" & integer'image(to_integer(dfromidx)) severity note;
      --end if;
      delayed_ram_muxI    := ram_shift_arrayI(to_integer(dfromidx));
      delayed_ram_muxQ    := ram_shift_arrayQ(to_integer(dfromidx));
      -- Here's where things get interesting
      -- the input for ram0 should use the 0th ram data when the fft_out_cnt mod g_wb_factor ==0, but a larger value for other points.
      data_to_ramI(idx)   <= delayed_ram_muxI(to_integer(dfromidx));
      data_to_ramQ(idx)   <= delayed_ram_muxQ(to_integer(dfromidx));
    end loop;
    ram_wr_address(g_wb_factor-1 downto 1)  <= ram_wr_address(g_wb_factor-2 downto 0);
    ram_write_en                            <= ram_write_en(g_wb_factor-2 downto 0) & valid_data_d1;
    if valid_data_d1='1' then
      if fft_out_ro_cnt=0 then
        ram_wr_address(0)                   <= ping_pong & to_unsigned(0,c_ram_wr_address_bits);
      elsif fft_out_ro_cnt(f_log2_ceil(g_wb_factor)-1 downto 0)=0 then
        ram_wr_address(0)(c_ram_wr_address_bits-1 downto 0)  <= ram_wr_address(0)(c_ram_wr_address_bits-1 downto 0) + ((c_cycle_offset)+1); -- this will make it loop back on it self offset by 1
      else
        ram_wr_address(0)(c_ram_wr_address_bits-1 downto 0)  <= ram_wr_address(0)(c_ram_wr_address_bits-1 downto 0) + (c_cycle_offset);
      end if;
    end if;

    if i_in_reset='1' then
      ping_pong       <= '0';
      fft_out_ro_cnt     <= (others => '0');
      valid_data_d1   <= '0';
      ram_write_en    <= (others => '0');
      --first_start_after_sync <= '0';
      clear_pipeline  <= '0';
    end if;
      
  end if;
end process fft_ram_write_proc;

reorder_ram_gen : for idx in 0 to g_wb_factor-1 generate
begin
  reorder_ram_instI : entity siriushdl.dual_port_memory_1_0
    generic map(
      g_data_width               => g_output_width,
      g_size                     => 2*(c_fft_size/g_wb_factor),
      g_reg_inputs_clka          => true,
      g_reg_outputs_clka         => true,
      g_reg_inputs_clkb          => true,
      g_reg_outputs_clkb         => true,
      g_with_byte_enable         => false,
      g_addr_conflict_resolution => "read_first",
      g_init_file                => "none",
      g_dual_clock               => false,
      g_fail_if_file_not_found   => false
    )
    port map(
      i_clkA                   => i_in_clk,
      i_resetA                 => i_in_reset,
      i_byte_write_enable_clkA => (others => '1'),
      i_write_enable_clkA      => ram_write_en(idx),
      i_address_clkA           => ram_wr_address(idx),
      i_wr_data_clkA           => std_logic_vector(data_to_ramI(idx)),
      o_rd_data_clkA           => open,
      i_clkB                   => i_in_clk,
      i_resetB                 => i_in_reset,
      i_byte_write_enable_clkB => (others => '0'),
      i_write_enable_clkB      => '0',
      i_address_clkB           => ram_rd_address,
      i_wr_data_clkB           => (others => '0'),
      signed(o_rd_data_clkB)   => ram_rd_dataI(idx)
    );
  reorder_ram_instQ : entity siriushdl.dual_port_memory_1_0
    generic map(
      g_data_width               => g_output_width,
      g_size                     => 2*(c_fft_size/g_wb_factor),
      g_reg_inputs_clka          => true,
      g_reg_outputs_clka         => true,
      g_reg_inputs_clkb          => true,
      g_reg_outputs_clkb         => true,
      g_with_byte_enable         => false,
      g_addr_conflict_resolution => "read_first",
      g_init_file                => "none",
      g_dual_clock               => false,
      g_fail_if_file_not_found   => false
    )
    port map(
      i_clkA                   => i_in_clk,
      i_resetA                 => i_in_reset,
      i_byte_write_enable_clkA => (others => '1'),
      i_write_enable_clkA      => ram_write_en(idx),
      i_address_clkA           => ram_wr_address(idx),
      i_wr_data_clkA           => std_logic_vector(data_to_ramQ(idx)),
      o_rd_data_clkA           => open,
      i_clkB                   => i_in_clk,
      i_resetB                 => i_in_reset,
      i_byte_write_enable_clkB => (others => '0'),
      i_write_enable_clkB      => '0',
      i_address_clkB           => ram_rd_address,
      i_wr_data_clkB           => (others => '0'),
      signed(o_rd_data_clkB)   => ram_rd_dataQ(idx)
    );
    
end generate reorder_ram_gen;

    o_dataI                   <= ram_rd_dataI;
    o_dataQ                   <= ram_rd_dataQ;
    o_data_en                 <= packet_data_valid_d3;
    o_data_start              <= packet_start_d3;
    o_data_last               <= packet_end_d3;


output_message_proc : process (i_in_clk)

variable reading_data : integer range 0 to 3 := 0;
begin
  if rising_edge(i_in_clk) then
    if reading_data=0 then
      -- always start at 0 when not currently reading.
      fft_out_cnt       <= to_unsigned(0,fft_out_cnt'length);
    end if;


    ram_rd_address      <= ping_pong_rd & fft_out_cnt(fft_out_cnt'length-2 downto 0);
    packet_start        <= '0';
    packet_end          <= '0';
    packet_data_valid   <= '0';

    packet_start_d1     <= packet_start;
    packet_end_d1       <= packet_end;
    packet_data_valid_d1<= packet_data_valid;
    
    packet_start_d2     <= packet_start_d1;
    packet_end_d2       <= packet_end_d1;
    packet_data_valid_d2<= packet_data_valid_d1;
    
    packet_start_d3     <= packet_start_d2;
    packet_end_d3       <= packet_end_d2;
    packet_data_valid_d3<= packet_data_valid_d2;

    if reading_data>0 then 
      packet_data_valid <= '1'; --once we start reading, we don't stop
      if fft_out_cnt=0 then
        packet_start    <= '1';
      end if;
      if fft_out_cnt=((c_fft_size/g_wb_factor)-1) then
        packet_end      <= '1';
        ping_pong_rd    <= not ping_pong_rd;
        fft_out_cnt     <= to_unsigned(0, fft_out_cnt'length);
        reading_data    := reading_data -1;
      else
        fft_out_cnt     <= fft_out_cnt + 1;
      end if;
    end if;




    ping_pong_d <= ping_pong_d(ping_pong_d'length-2 downto 0) & ping_pong;
    if (ping_pong_d(ping_pong_d'length-1) /= ping_pong_d(ping_pong_d'length-2))  then
      reading_data  := reading_data + 1;
    end if;

    if i_in_reset='1' then
      fft_out_cnt   <= to_unsigned(0, fft_out_cnt'length);
      reading_data  := 0;
      ping_pong_rd  <= '0';
      --meta_reseth   <= '0'; -- we'll only hold reset based on the sync signal for this case, but that should happen since sync='1' during reset.
    end if;
  end if;
end process output_message_proc;


end architecture math_fft_output_reorder_1_0_arch;