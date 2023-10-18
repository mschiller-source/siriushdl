--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  axis_width_adapter_1_0
-- Created by: Matthew Schiller
-- Created on: Oct 17, 2023
-- Description: Converts an axi bus from one input width to another output width
-- supports arbitrary input/output widths
-- If Tlast occurs the the buffer will be flushed.
--
-- Packing will occur in the following fashion:
-- 16 in; 32 out
-- 31....16 15....00
-- sample 0 Sample 1

-- 18 in 32 out [fully packed 16 words in, 9 words out]
-- Output 0:
-- 31..............14 13..............00
--  sample 0 (17:00)   sample 1 (17:04)
-- Output 1:
-- 31..............28 27..............10 09..............00
--  sample 1 (04:00)   sample 2 (17:00)   sample 3 (17:08)
-- Output 2:
-- 31..............24 23..............06 05..............00
--  sample 3 (07:00)   sample 4 (17:00)   sample 5 (17:12)
-- Output 3:
-- 31..............20 19..............02 01..............00
--  sample 5 (11:00)   sample 6 (17:00)   sample 7 (17:16)
-- Output 4:
-- 31..............16 15..............00 
--  sample 7 (15:00)   sample 8 (17:02)
-- Output 5:
-- 31..............30 29..............12 11..............00
--  sample 8 (01:00)   sample 9 (17:00)   sample 10 (17:06)
-- Output 6:
-- 31..............26 25..............08 07..............00
--  sample 10 (05:00)  sample 11 (17:00)  sample 12 (17:10)
-- Output 7:
-- 31..............22 21..............04 03..............00
--  sample 12 (09:00)  sample 13 (17:00)  sample 14 (17:14)
-- Output 8:
-- 31..............18 17..............00  
--  sample 14 (13:00)  sample 15 (17:00)

-- 18 in 32 out [early "tlast" packed 14 words in, 8 words out]  -- finall word zero packed in lsbs
-- Output 0:
-- 31..............14 13..............00
--  sample 0 (17:00)   sample 1 (17:04)
-- Output 1:
-- 31..............28 27..............10 09..............00
--  sample 1 (04:00)   sample 2 (17:00)   sample 3 (17:08)
-- Output 2:
-- 31..............24 23..............06 05..............00
--  sample 3 (07:00)   sample 4 (17:00)   sample 5 (17:12)
-- Output 3:
-- 31..............20 19..............02 01..............00
--  sample 5 (11:00)   sample 6 (17:00)   sample 7 (17:16)
-- Output 4:
-- 31..............16 15..............00 
--  sample 7 (15:00)   sample 8 (17:02)
-- Output 5:
-- 31..............30 29..............12 11..............00
--  sample 8 (01:00)   sample 9 (17:00)   sample 10 (17:06)
-- Output 6:
-- 31..............26 25..............08 07..............00
--  sample 10 (05:00)  sample 11 (17:00)  sample 12 (17:10)
-- Output 7:
-- 31..............22 21..............04 03..............00
--  sample 12 (09:00)  sample 13 (17:00)       "0000"


-- Block can also be used to take a wide bus and make it smaller..  
-- 36 in 16 out  [fully packed]
-- Output 0:
-- 15..............00
--  sample 0 (35:20)
-- Output 1:
-- 15..............00
--  sample 0 (19:04)
-- Output 2:
-- 15..............12 11..............00
--  sample 0 (03:00)   sample 1 (35:24)
-- Output 3:
-- 15..............00
--  sample 1 (23:08)
-- Output 4:
-- 15..............08 07..............00
--  sample 1 (07:00)   sample 2 (35:28)
-- Output 5:
-- 15..............00
--  sample 2 (27:12)
-- Output 6:
-- 15..............04 04..............00
--  sample 2 (11:00)   sample 3 (35:32)
-- Output 7:
-- 15..............00
--  sample 3 (31:16)
-- Output 8:
-- 15..............00
--  sample 3 (15:00)

--------------------------------------------------------------------------------
-- Copyright NRAO 10/17/2023
--------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use ieee.numeric_std.all;
use IEEE.math_real.all;
library cern_general_cores;
library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;

entity axis_width_adapter_1_0 is
  GENERIC
  (
    g_input_width_tdata       : natural := 16;  -- NOTE TSTRB, are NOT supported by this block and are not handled, output TSTRB will be '1' and input TSTRB will be ignored.   A wrapper for this block or a derivative could be made to support those signals
                                                -- Because this block can support non-standard sizes (eg 18 bits), the block will round up TSTRB/TKEEP to next higher multiple of 8
                                                -- we will never use TSTRB (always set to '1') on output, and ignored on input.  But output Tkeep will be set based on used bits.
                                                
    g_output_width_tdata      : natural := 32;
    g_input_has_start         : boolean := false;
    g_use_tid                 : boolean := false;  -- buffer the TID signal through the buffer when true; when false TID will be set to 0 on the output o_controller_axis
    g_use_tuser               : boolean := false;  -- when true: buffer the TUSER signal through the buffer, when false TUSER will be dropped and be set to 0 on the output o_controller_axis
    g_use_tdest               : boolean := false  -- when true: buffer the TDEST signal through the buffer, when false TDEST will be dropped and be set to 0 on the output o_controller_axis

  );
  Port 
  ( 

      -- Worker[slave] input port (From Controller [master])
      i_clk             : in  STD_LOGIC;
      i_reset           : in  STD_LOGIC;
      i_worker_axis     : in t_axi_s_c_to_w;
      o_worker_axis     : out t_axi_s_w_to_c;
    

      -- Controller [master] output port (to workers [slaves])
      o_controller_axis : out t_axi_s_c_to_w;
      i_controller_axis : in t_axi_s_w_to_c;
     
      o_out_fifo_ovf    : out std_logic;   -- Out fifo overflow flag  on cclk
      o_data_fifo_uf    : out std_logic;   -- Data fifo underflow on cclk
      o_data_fifo_ovf   : out std_logic   -- Data fifo overflow flag  on wclk
   );
end axis_width_adapter_1_0;

architecture axis_width_adapter_1_0_arch of axis_width_adapter_1_0 is
constant c_byte_enable_out_length : integer := integer(ceil(real(g_output_width_tdata)/8.0));

signal tready                     : std_logic;
constant c_input_bqual_all_ones   : std_logic_vector(i_worker_axis.tkeep'length-1 downto 0) := (others => '1');
signal buffer_axis_to_logic       : t_axi_s_w_to_c;
signal logic_axis_to_buffer       : t_axi_s_c_to_w(tdata(g_output_width_tdata-1 downto 0),tstrb(c_byte_enable_out_length-1 downto 0),tkeep(c_byte_enable_out_length-1 downto 0),tid(i_worker_axis.tid'length-1 downto 0),tuser(i_worker_axis.tuser'length-1 downto 0),tdest(i_worker_axis.tdest'length-1 downto 0));

begin

  
  output_eq_input : if g_input_width_tdata=g_output_width_tdata generate
  begin
    -- this is the degenerate case but let's generate a start bit because this block normally does
    add_start : if g_input_has_start generate
    begin
      o_out_fifo_ovf      <= '0';
      o_data_fifo_uf      <= '0';
      o_data_fifo_ovf     <= '0';
      o_worker_axis       <= i_controller_axis;
      o_controller_axis   <= i_worker_axis;
    else generate
      o_out_fifo_ovf      <= '0';
      o_data_fifo_uf      <= '0';
      o_data_fifo_ovf     <= '0';
      add_start : entity siriushdl.axis_start_packet_generator_1_0
        port map(
          i_axis_clk   => i_clk,
          i_axis_reset => i_reset,
          i_w00_axis   => i_worker_axis,
          o_w00_axis   => o_worker_axis,
          o_c00_axis   => o_controller_axis,
          i_c00_axis   => i_controller_axis
        );
    end generate;   
  end generate output_eq_input;

  output_smaller_inputgen : if g_input_width_tdata>g_output_width_tdata generate
  begin
    assert false report "Not implemented yet!" severity failure;
  end generate output_smaller_inputgen;

  output_larger_inputgen : if g_input_width_tdata<g_output_width_tdata generate
  begin
    o_worker_axis.tready <= tready;
    width_adapter_proc : process(i_clk)
    variable bit_start_in_output  : integer range 0 to g_output_width_tdata  := 0;
    variable bits_in_cache        : integer range 0 to g_input_width_tdata  := 0;
    variable bits_to_use          : integer range 0 to g_input_width_tdata  := 0;
    variable cachev               : std_logic_vector(g_input_width_tdata-1 downto 0) := (others => '0');
    variable start_of_packet      : std_logic := '0';
    variable output_last_word     : std_logic := '0';
    begin
      if rising_edge(i_clk) then
        logic_axis_to_buffer.tvalid   <= '0'; -- default this to not valid
        logic_axis_to_buffer.tstrb    <= (others => '1');  -- we don't support TSTRB.
        logic_axis_to_buffer.tkeep    <= (others => '1');
        if logic_axis_to_buffer.tvalid='1' and logic_axis_to_buffer.tstart='1' then
          -- this data should've been accepted
          logic_axis_to_buffer.tstart <= '0';
        end if;
        if logic_axis_to_buffer.tvalid='1' and logic_axis_to_buffer.tlast='1' then
          -- this data should've been accepted
          logic_axis_to_buffer.tlast <= '0';
        end if;
        if output_last_word='1' then
          output_last_word              := '0';
          logic_axis_to_buffer.tdata(bit_start_in_output-1 downto bit_start_in_output-bits_in_cache) <= cachev(bits_in_cache-1 downto 0);
          
          logic_axis_to_buffer.tlast                                                                 <= '1';
          logic_axis_to_buffer.tvalid                                                                <= '1';
          bit_start_in_output                                                                        := bit_start_in_output-bits_in_cache;
          logic_axis_to_buffer.tdata(bit_start_in_output-1 downto 0)                                 <= (others => '0');
          for benable in 0 to c_byte_enable_out_length-1 loop
            --report "bit_start_in_output=" & integer'image(bit_start_in_output) & " benable=" & integer'image(benable) & " benable+1 * 8=" & integer'image(((benable+1)*8)) severity note;
            if bit_start_in_output>=((benable+1)*8) then
              -- if any bit is used in the byte, leave tkeep '1' from the default.
              logic_axis_to_buffer.tkeep(benable) <= '0';
            end if;
          end loop;

          bit_start_in_output := g_output_width_tdata;
          bits_in_cache       := 0;
        elsif i_worker_axis.tvalid='1' and tready='1' then
          -- error checks
          assert i_worker_axis.tstrb=c_input_bqual_all_ones report "axis_width_adapter_1_0: Tstrb not equal to '1'" severity failure;
          if i_worker_axis.tlast='0' then
            assert i_worker_axis.tkeep=c_input_bqual_all_ones report "axis_width_adapter_1_0: Tkeep must be all '1' except whenTlast='1'" severity failure;
          end if;

          
          if start_of_packet='1' then
            -- capture the meta data at the start of a packet
            logic_axis_to_buffer.tuser  <= i_worker_axis.tuser;
            logic_axis_to_buffer.tid    <= i_worker_axis.tid;
            logic_axis_to_buffer.tdest  <= i_worker_axis.tdest;
            start_of_packet             := '0';
            logic_axis_to_buffer.tstart <= '1'; -- this will be a start of packet... eventually....
          end if;

          -- first handle any data that is already in the input cache, since the output is larger that means we should always be able to use all of the remaining cache.
          logic_axis_to_buffer.tdata(bit_start_in_output-1 downto bit_start_in_output-bits_in_cache) <= cachev(bits_in_cache-1 downto 0);
          bit_start_in_output := bit_start_in_output - bits_in_cache;
          cachev              := i_worker_axis.tdata;
          bits_in_cache       := g_input_width_tdata;
          -- now we should consume as much of the remainder as possible
          bits_to_use         := minimum(bit_start_in_output,bits_in_cache);
          logic_axis_to_buffer.tdata(bit_start_in_output-1 downto bit_start_in_output-bits_to_use)   <= cachev(bits_in_cache-1 downto bits_in_cache-bits_to_use);
          bit_start_in_output := bit_start_in_output - bits_to_use;
          bits_in_cache       := bits_in_cache - bits_to_use;

          if i_worker_axis.tlast='1' then
            -- if we've consumed all possible bits of the cache then there will be nothing to do the next cycle and we should generate a tlast in this cycle
            start_of_packet           := '1';
            if bits_in_cache=0 then
              logic_axis_to_buffer.tlast  <= '1';
              logic_axis_to_buffer.tvalid <= '1';
              if bit_start_in_output>0 then
                logic_axis_to_buffer.tdata(bit_start_in_output-1 downto 0) <= (others => '0');
                for benable in 0 to c_byte_enable_out_length-1 loop
                  if bit_start_in_output>=((benable+1)*8) then
                    -- if any bit is used in the byte, leave tkeep '1' from the default.
                    logic_axis_to_buffer.tkeep(benable) <= '0';
                  end if;
                end loop;
              end if;
              bit_start_in_output := g_output_width_tdata; -- default back to the top of the word
            else
              -- this isn't the last word on the output, but we'll generate that next cycle.
              output_last_word            := '1';
            end if;
          end if;
        
          if bit_start_in_output=0 then
            logic_axis_to_buffer.tvalid <= '1';
            bit_start_in_output := g_output_width_tdata; -- default back to the top of the word
          end if;
        end if;

        if bits_in_cache<g_output_width_tdata and output_last_word='0' then
          tready      <= buffer_axis_to_logic.tready;
        else
          tready      <= '0';
        end if;

        if i_reset='1' then
          bits_in_cache       := 0;
          bit_start_in_output := g_output_width_tdata;
          tready              <= '1';
          start_of_packet     := '1';
          output_last_word    := '0';
          logic_axis_to_buffer.tvalid <= '0';
          logic_axis_to_buffer.tlast  <= '0';
        end if;
      end if;
    end process width_adapter_proc;
    out_buffer : entity siriushdl.axis_buffer_1_0
      generic map(
        g_data_buffsize           => 32,
        g_meta_buffsize           => 16,
        g_data_almost_full_thresh => 8,
        g_meta_almost_full_thresh => 8,
        g_axi_mode_input          => false,
        g_tstart_exists           => true,
        g_packet_mode             => false,
        g_max_packet_size         => 8192,
        g_use_meta_fifo           => true,
        g_use_tid                 => g_use_tid,
        g_use_tuser               => g_use_tuser,
        g_use_tdest               => g_use_tdest,
        g_async_fifo              => false
      )
      port map(
        i_axis_wclk     => i_clk,
        i_axis_wreset   => i_reset,
        i_w00_axis      => logic_axis_to_buffer,
        o_w00_axis      => buffer_axis_to_logic,
        o_meta_fifo_ovf => open,
        o_data_fifo_ovf => o_data_fifo_ovf,
        i_axis_cclk     => i_clk,
        i_axis_creset   => i_reset,
        o_c00_axis      => o_controller_axis,
        i_c00_axis      => i_controller_axis,
        o_out_fifo_ovf  => o_out_fifo_ovf,
        o_data_fifo_uf  => o_data_fifo_uf,
        o_meta_fifo_uf  => open,
        i_read_packet   => '1'
      );
  end generate output_larger_inputgen;

      


      


end architecture axis_width_adapter_1_0_arch;
