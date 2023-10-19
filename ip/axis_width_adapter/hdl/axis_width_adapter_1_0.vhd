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
    g_input_uses_tkeep        : boolean := false;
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
--constant c_byte_enable_in_length  : integer := integer(ceil(real(g_input_width_tdata)/8.0));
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

  resizer_gen : if g_input_width_tdata/=g_output_width_tdata generate
  constant c_bit_shift_width  : integer := 4*maximum(g_output_width_tdata,g_input_width_tdata);
  signal shift_reg            : std_logic_vector(c_bit_shift_width-1 downto 0);
  
  --signal tready_int           : std_logic := '0';
  signal pstart_flag          : std_logic := '1';
  signal latched_tid          : std_logic_vector(i_worker_axis.tid'length-1 downto 0);
  signal latched_tuser        : std_logic_vector(i_worker_axis.tuser'length-1 downto 0);
  signal latched_tdest        : std_logic_vector(i_worker_axis.tdest'length-1 downto 0);
  signal tlast_ptrS           : integer range 0 to c_bit_shift_width-1; -- @suppress "signal tlast_ptrS is never read"
  signal tstart_ptrS          : integer range 0 to c_bit_shift_width-1; -- @suppress "signal tstart_ptrS is never read"
  signal write_pointerS       : integer range 0 to c_bit_shift_width-1; -- @suppress "signal write_pointerS is never read"
  signal read_pointerS        : integer range 0 to c_bit_shift_width-1; -- @suppress "signal read_pointerS is never read"
  signal bits_in_shift_regS   : integer range 0 to c_bit_shift_width; -- @suppress "signal bits_in_shift_regS is never read"
  signal bit_to_readS         :  integer range 0 to g_output_width_tdata; -- @suppress "signal bit_to_readS is never read"
  begin
    --assert false report "Not implemented yet!" severity failure;
    -- The input Width is larger than the output width, so we know that we are going to take multiple cycles
    
    o_worker_axis.tready <= tready;

    width_adapter_proc : process (i_clk)

    variable bits_in_shift_reg  : integer range 0 to c_bit_shift_width;
    variable write_pointer      : integer range 0 to c_bit_shift_width-1;
    variable read_pointer       : integer range 0 to c_bit_shift_width-1;
    variable tlast_ptr          : integer range 0 to c_bit_shift_width-1;
    variable tstart_ptr         : integer range 0 to c_bit_shift_width-1;
    variable tlast_ptr_valid    : std_logic;
    variable tstart_ptr_valid   : std_logic;
    variable num_bits_to_read   : integer range 0 to g_output_width_tdata;
    variable bit_to_read        : integer range 0 to g_output_width_tdata;
    begin
      if rising_edge(i_clk) then
        if bits_in_shift_reg<=(c_bit_shift_width-(2*g_input_width_tdata)) then -- theres at least 2 input cells left in shift reg.  we can accept more data. since buffer is 4x the larger size, this should mean there is an output word in the shift register whenever we use flow control => no deadlocks.
          tready              <= '1';
        else
          tready              <= '0';
        end if;
        if buffer_axis_to_logic.tready='0' then
          tready              <= '0';
        end if;
        -- READ Side
        -- for better timing put the read size before the write side so data can't just "pass" through the shift register, but will always be there for at least one cycle.
        logic_axis_to_buffer.tvalid   <= '0';

        if bits_in_shift_reg>0 then
          if bit_to_read = 0 then
            logic_axis_to_buffer.tkeep  <= (others => '0');
            logic_axis_to_buffer.tstrb  <= (others => '1');
            logic_axis_to_buffer.tlast  <= '0';
            logic_axis_to_buffer.tstart <= '0';
            logic_axis_to_buffer.tdata  <= (others => '0');
          end if;
          num_bits_to_read := minimum(g_output_width_tdata-bit_to_read,bits_in_shift_reg);
          for bidx in 1 to num_bits_to_read loop
            logic_axis_to_buffer.tdata(bit_to_read)  <= shift_reg(read_pointer);
            if read_pointer=tstart_ptr and tstart_ptr_valid='1' then
              -- this is a start word!
              -- this logic assumes the least sifnificant bit is marked "start" by the write side.
              logic_axis_to_buffer.tstart         <= '1';
              logic_axis_to_buffer.tuser          <= latched_tuser;
              logic_axis_to_buffer.tid            <= latched_tid;
              logic_axis_to_buffer.tdest          <= latched_tdest;
              tstart_ptr_valid                    := '0';
            end if;
            logic_axis_to_buffer.tkeep(bit_to_read/8)  <= '1';
            if read_pointer=tlast_ptr and tlast_ptr_valid='1' then
              -- this is the last valid bit bail out of this loop so we don't use bits from the next packet
              logic_axis_to_buffer.tlast          <= '1';
              tlast_ptr_valid                     := '0';
              bits_in_shift_reg                   := bits_in_shift_reg -1;
              if read_pointer=c_bit_shift_width-1 then
                read_pointer     := 0; -- loop this instead of incrementing it
              else
                read_pointer     := read_pointer+1;
              end if;
              bit_to_read        := g_output_width_tdata; -- force this word out!
              exit;
            end if;
            bits_in_shift_reg                     := bits_in_shift_reg -1;
            if read_pointer=c_bit_shift_width-1 then
              read_pointer        := 0; -- loop this instead of incrementing it
            else
              read_pointer        := read_pointer+1;
            end if; 
            bit_to_read           := bit_to_read +1;       
          end loop;
          if bit_to_read=g_output_width_tdata then
            logic_axis_to_buffer.tvalid           <= '1';
            bit_to_read                           := 0;
          end if;
        end if;


        -- write side
        if tready='1' and i_worker_axis.tvalid='1' then
          -- write into the shift reg

          assert i_worker_axis.tstrb=c_input_bqual_all_ones report "axis_width_adapter_1_0: Tstrb not equal to '1'" severity failure;
          if i_worker_axis.tlast='0' then
             assert i_worker_axis.tkeep = c_input_bqual_all_ones report "axis_width_adapter_1_0: Tkeep must be all '1' except whenTlast='1'" severity failure;
          end if;
          if pstart_flag='1' then
            -- record the start location
            assert tstart_ptr_valid='0' report "Latched TID/TUSER/TDEST not consumed before they are wiped out, this size of width adaption + enable pattern is broken, to fix a meta fifo needs to be implemented" severity failure;
            tstart_ptr        := write_pointer;
            pstart_flag       <= '0';
            tstart_ptr_valid  := '1';
            latched_tid       <= i_worker_axis.tid;
            latched_tuser     <= i_worker_axis.tuser;
            latched_tdest     <= i_worker_axis.tdest;
          end if; 
          if g_input_uses_tkeep=false then
            for bidx in 0 to g_input_width_tdata-1 loop
              shift_reg(write_pointer)      <= i_worker_axis.tdata(bidx);
              bits_in_shift_reg   := bits_in_shift_reg + 1;
              if i_worker_axis.tlast='1' then
                tlast_ptr         := write_pointer;
                tlast_ptr_valid   := '1';
                pstart_flag       <= '1';
              end if;
              if write_pointer=c_bit_shift_width-1 then
                write_pointer     := 0; -- loop this instead of incrementing it
              else
                write_pointer     := write_pointer+1;
              end if;
            end loop;
            assert i_worker_axis.tkeep=c_input_bqual_all_ones report "axis_width_adapter_1_0: Tkeep must be all '1'" severity failure;
          else
            for bidx in 0 to g_input_width_tdata-1 loop
              if i_worker_axis.tlast='0' or i_worker_axis.tkeep(bidx/8)='1' then
                shift_reg(write_pointer)      <= i_worker_axis.tdata(bidx);
                bits_in_shift_reg   := bits_in_shift_reg + 1;
                if i_worker_axis.tlast='1' then
                  tlast_ptr         := write_pointer;
                  assert tlast_ptr_valid='0' report "Packet ended again before previous packet end consumed" severity failure;
                  tlast_ptr_valid   := '1';
                  pstart_flag       <= '1';
                end if;
                if write_pointer=c_bit_shift_width-1 then
                  write_pointer     := 0; -- loop this instead of incrementing it
                else
                  write_pointer     := write_pointer+1;
                end if;
              end if;
            end loop;
            if i_worker_axis.tlast='0' then
              assert i_worker_axis.tkeep=c_input_bqual_all_ones report "axis_width_adapter_1_0: Tkeep must be all '1' when tlast='0'" severity failure;
            end if;
          end if;

        end if;
        tlast_ptrS           <= tlast_ptr;
        tstart_ptrS          <= tstart_ptr;
        write_pointerS       <= write_pointer;
        read_pointerS        <= read_pointer;
        bits_in_shift_regS   <= bits_in_shift_reg;
        bit_to_readS         <= bit_to_read;


        if i_reset='1' then
          write_pointer       := 0;
          read_pointer        := 0;
          tlast_ptr           := 0;
          tstart_ptr          := 0;
          pstart_flag         <= '1';
          tstart_ptr_valid    := '0';
          tlast_ptr_valid     := '0';
          logic_axis_to_buffer.tvalid <= '0';
          bit_to_read         := 0;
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
  end generate resizer_gen;

end architecture axis_width_adapter_1_0_arch;
