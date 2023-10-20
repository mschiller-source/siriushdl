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
    g_input_width_tdata       : natural ;  -- NOTE TSTRB, are NOT supported by this block and are not handled, output TSTRB will be '1' and input TSTRB will be ignored.   A wrapper for this block or a derivative could be made to support those signals
                                                -- Because this block can support non-standard sizes (eg 18 bits), the block will round up TSTRB/TKEEP to next higher multiple of 8
                                                -- we will never use TSTRB (always set to '1') on output, and ignored on input.  But output Tkeep will be set based on used bits.
                                                
    g_output_width_tdata      : natural ;
    --g_input_has_start         : boolean := false;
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
constant c_bit_shift_width  : integer := 4*maximum(g_output_width_tdata,g_input_width_tdata);
constant c_byte_enable_out_length : integer := integer(ceil(real(g_output_width_tdata)/8.0));
constant c_ratio                  : integer := (g_input_width_tdata/g_output_width_tdata); -- when this ratio is high we need to change threshold to get extra time.
constant c_data_depth             : integer := 2**f_log2_ceil(2*c_ratio + 32);
constant c_data_af_threshold      : integer := 4+c_ratio;
signal tready                     : std_logic;
constant c_input_bqual_all_ones   : std_logic_vector(i_worker_axis.tkeep'length-1 downto 0) := (others => '1');
signal buffer_axis_to_logic       : t_axi_s_w_to_c;
signal logic_axis_to_buffer       : t_axi_s_c_to_w(tdata(g_output_width_tdata-1 downto 0),tstrb(c_byte_enable_out_length-1 downto 0),tkeep(c_byte_enable_out_length-1 downto 0),tid(i_worker_axis.tid'length-1 downto 0),tuser(i_worker_axis.tuser'length-1 downto 0),tdest(i_worker_axis.tdest'length-1 downto 0));


signal shift_reg            : std_logic_vector(c_bit_shift_width-1 downto 0);

--signal tready_int           : std_logic := '0';
signal pstart_flag          : std_logic := '1';
signal latched_tid          : std_logic_vector(i_worker_axis.tid'length-1 downto 0);
signal latched_tuser        : std_logic_vector(i_worker_axis.tuser'length-1 downto 0);
signal latched_tdest        : std_logic_vector(i_worker_axis.tdest'length-1 downto 0);
begin
    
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
    -- READ Side
    -- for better timing put the read size before the write side so data can't just "pass" through the shift register, but will always be there for at least one cycle.
    logic_axis_to_buffer.tvalid   <= '0';

    if bits_in_shift_reg>0 and buffer_axis_to_logic.tready='1' then
      if bit_to_read = 0 then
        logic_axis_to_buffer.tkeep  <= (others => '0');
        logic_axis_to_buffer.tstrb  <= (others => '1');
        logic_axis_to_buffer.tlast  <= '0';
        logic_axis_to_buffer.tstart <= '0';
        logic_axis_to_buffer.tdata  <= (others => '0');
      end if;
      num_bits_to_read := minimum(g_output_width_tdata-bit_to_read,bits_in_shift_reg);
      for bidx in 1 to g_output_width_tdata loop
        if bidx<=num_bits_to_read then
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
        end if;     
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
    g_data_buffsize           => c_data_depth,
    g_meta_buffsize           => 16,
    g_data_almost_full_thresh => c_data_af_threshold,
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


end architecture axis_width_adapter_1_0_arch;
