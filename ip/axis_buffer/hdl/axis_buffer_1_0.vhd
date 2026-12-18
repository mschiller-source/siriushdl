--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  axis_buffer_1_0
-- Created by: Matthew Schiller
-- Created on: September 27, 2023
-- Description: Buffers an incoming AXI stream into a fifo, create a new stream
-- on the read-side of the fifo.  Allows clock crossing

-- Can use Tready as either an AXI-complaint Tready signal (stop immediately) or
-- can use Tready has a wait signal that will stop in a pipeline way.
-- In packet mode, the read side won't read a packet until the full packet is in the buffer

--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA
--------------------------------------------------------------------------------

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use ieee.numeric_std.all;
use IEEE.math_real.all;
library cern_general_cores;
library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;

entity axis_buffer_1_0 is
  GENERIC
  (
    g_data_buffsize           : natural := 1024;
    g_meta_buffsize           : natural := 32;
    g_data_almost_full_thresh : natural := 8;    -- setting this below 8 could cause problems depending on your clock rates and input/output data patterns
    g_meta_almost_full_thresh : natural := 8;    -- setting this below 8 could cause problems depending on your clock rates and input/output data patterns

    g_axi_mode_input          : boolean := true; --when false, Tready acts like a "wait" signal .  Tready='0' means the fifo is almost full, so please stop sending data.  However even when '0' the buffer will still accept incoming data if Tvalid='1'
                                                 -- when true Tready is used as specified by the AXIS specification
    g_axi_mode_output         : boolean := true; -- When false the input Tready act list a wait signal and the down stream host is assumed to accept N extra valids after tready.name, otherwise a skid buffer is used.

    g_tstart_exists           : boolean := false;  -- typically AXI streaming does not have tstart, we'll create it if this is false.
    g_packet_mode             : boolean := false;  -- when true the read-side of the buffer waits for an entire packet to be in the buffer (eg a tlast has been received) before the buffer is read.
                                                   -- when false the buffer is read as quickly as data becomes available
    g_max_packet_size         : integer := 512;    -- Max packet size in packet mode.  In non packet mode, there is no max packet size.

    g_use_meta_fifo           : boolean := true;
    -- TID/TUser/Tdest are considered meta data, and assumed to only change on the first sample of a packet when g_use_meta_fifo=true; when g_use_meta_fifo=false, these fields are treated as data;
    g_use_tid                 : boolean := false;  -- buffer the TID signal through the buffer when true; when false TID will be set to 0 on the output o_c00_axis
    g_use_tuser               : boolean := false;  -- when true: buffer the TUSER signal through the buffer, when false TUSER will be dropped and be set to 0 on the output o_c00_axis
    g_use_tdest               : boolean := false;  -- when true: buffer the TDEST signal through the buffer, when false TDEST will be dropped and be set to 0 on the output o_c00_axis
    
    g_async_fifo              : boolean := false   -- if true, use an Async FIFO to cross clock domains, the user should supply two different clocks on the read/write side.  if false be sure to set both clocks to the same clock domain.
  );
  Port 
  ( 

      -- Worker[slave] input port (From Controller [master])
      i_axis_wclk       : in  STD_LOGIC;
      i_axis_wreset     : in  STD_LOGIC;
      i_w00_axis        : in t_axi_s_c_to_w;
      o_w00_axis        : out t_axi_s_w_to_c;

      o_meta_fifo_ovf   : out std_logic;  -- Meta fifo overflow flag  on wclk
      o_data_fifo_ovf   : out std_logic;  -- Data fifo overflow flag  on wclk
      
      

      -- Controller [master] output port (to workers [slaves])
      i_axis_cclk       : in  STD_LOGIC;
      i_axis_creset     : in  STD_LOGIC;
      o_c00_axis        : out t_axi_s_c_to_w;
      i_c00_axis        : in t_axi_s_w_to_c;
      o_out_fifo_ovf    : out std_logic;   -- Out fifo overflow flag  on cclk
      o_data_fifo_uf    : out std_logic;   -- Data fifo underflow on cclk
      o_meta_fifo_uf    : out std_logic;   -- Meta fifo underflow on cclk

      i_read_packet     : in std_logic := '1'   -- When g_packet_mode='1' driving this low will prevent generation of new packets at the end of a packet. 
     
   );
end axis_buffer_1_0;

architecture axis_buffer_1_0_arch of axis_buffer_1_0 is

function f_calc_meta_width(use_meta_fifo : boolean; use_tid : boolean; use_tuser : boolean; use_tdest : boolean; use_packet_mode : boolean; tid_length : integer; tuser_length : integer; tdest_length : integer; count_width : integer) return integer is
variable tmeta_width : integer range 0 to 65535;
begin
  tmeta_width := 0;

  if use_meta_fifo then
    if use_tid then
      tmeta_width := tmeta_width + tid_length;
    end if;
    if use_tuser then
      tmeta_width := tmeta_width + tuser_length;
    end if;
    if use_tdest then
      tmeta_width := tmeta_width + tdest_length;
    end if;
    if use_packet_mode then
      tmeta_width := tmeta_width + count_width;
    end if;
  end if;
  if tmeta_width>0 then
    return tmeta_width;
  else
    return 1; -- avoid zero length tmeta
  end if;
end function f_calc_meta_width;

function f_calc_data_width(use_meta_fifo : boolean; use_tid : boolean; use_tuser : boolean; use_tdest : boolean; tid_length : integer; tuser_length : integer; tdest_length : integer; tdata_length : integer) return integer is
variable tdata_width : integer range 0 to 65535;
begin
  tdata_width := tdata_length; -- we always have the length of the data.
  tdata_width := tdata_width + (2**(f_log2_ceil(tdata_length)-2)); -- Tstrb and Tkeep each add tdata_length/8 but use log2 ceil to make sure we get a rounded value.
  tdata_width := tdata_width + 2; -- room for tstart and tlast
  if use_meta_fifo=false then
    if use_tid then
      tdata_width := tdata_width + tid_length;
    end if;
    if use_tuser then
      tdata_width := tdata_width + tuser_length;
    end if;
    if use_tdest then
      tdata_width := tdata_width + tdest_length;
    end if;
  end if;
  if tdata_width>0 then
    return tdata_width;
  else
    return 1; -- avoid zero length tmeta
  end if;
end function f_calc_data_width;

constant c_packet_length_width          : integer := f_log2_ceil(g_max_packet_size) + 1;
constant c_tid_lsb_bit_in_meta          : integer := 0;
constant c_tuser_lsb_bit_in_meta        : integer := sel_a_b(g_use_tid,i_w00_axis.tid'length,c_tid_lsb_bit_in_meta);
constant c_tdest_lsb_bit_in_meta        : integer := sel_a_b(g_use_tuser,i_w00_axis.tuser'length+c_tuser_lsb_bit_in_meta,c_tuser_lsb_bit_in_meta);
constant c_packet_length_bit_in_meta    : integer := sel_a_b(g_use_tdest,i_w00_axis.tdest'length+c_tdest_lsb_bit_in_meta,c_tdest_lsb_bit_in_meta);

constant c_meta_width                   : integer := f_calc_meta_width(g_use_meta_fifo,g_use_tid,g_use_tuser,g_use_tdest,g_packet_mode,i_w00_axis.tid'length,i_w00_axis.tuser'length,i_w00_axis.tdest'length,c_packet_length_width);
constant c_data_width                   : integer := f_calc_data_width(g_use_meta_fifo,g_use_tid,g_use_tuser,g_use_tdest,i_w00_axis.tid'length,i_w00_axis.tuser'length,i_w00_axis.tdest'length,i_w00_axis.tdata'length);
constant c_maxmeta_width                : integer := f_calc_meta_width(true,true,true,true,true,i_w00_axis.tid'length,i_w00_axis.tuser'length,i_w00_axis.tdest'length,c_packet_length_width);
constant c_maxdata_width                : integer := f_calc_data_width(false,true,true,true,i_w00_axis.tid'length,i_w00_axis.tuser'length,i_w00_axis.tdest'length,i_w00_axis.tdata'length);


signal packet_len_count                 : unsigned(c_packet_length_width-1 downto 0);
signal meta_fifo_in                     : std_logic_vector(c_maxmeta_width-1 downto 0);
signal data_fifo_in                     : std_logic_vector(c_maxdata_width-1 downto 0);
signal data_fifo_wren                   : std_logic;
signal meta_fifo_wren                   : std_logic;

signal meta_fifo_in_d1                  : std_logic_vector(c_meta_width-1 downto 0);
signal data_fifo_in_d1                  : std_logic_vector(c_data_width-1 downto 0);
signal data_fifo_out_rdclk              : std_logic_vector(c_data_width-1 downto 0);
signal data_fifo_out_rdclk_d1           : std_logic_vector(c_data_width-1 downto 0);
signal data_fifo_out_rdclk_d2           : std_logic_vector(c_data_width-1 downto 0);
signal data_fifo_out_rdclk_d3           : std_logic_vector(c_data_width-1 downto 0);
signal data_fifo_out_rdclk_d4           : std_logic_vector(c_data_width-1 downto 0);

signal data_fifo_rd_valid               : std_logic;
signal data_fifo_rd_valid_d1            : std_logic;
signal data_fifo_rd_valid_d2            : std_logic;
signal data_fifo_rd_valid_d3            : std_logic;
signal data_fifo_rd_valid_d4            : std_logic;

signal data_fifo_wren_d1                : std_logic;
signal meta_fifo_wren_d1                : std_logic;
signal meta_fifo_rdvalid_rdclk          : std_logic; -- @suppress "signal meta_fifo_rdvalid_rdclk is never read"


constant c_tusertkeep_length            : integer := integer(ceil(real(i_w00_axis.tdata'length)/(8.0)));--(2**(f_log2_ceil(i_w00_axis.tdata'length)-3));

constant c_data_lsb_bit_in_data         : integer := 0;
constant c_data_tstrb_lsb_bin_in_data   : integer := c_data_lsb_bit_in_data + i_w00_axis.tdata'length;
constant c_data_tkeep_lsb_bin_in_data   : integer := c_data_tstrb_lsb_bin_in_data + c_tusertkeep_length;
constant c_data_tstart_in_data          : integer := c_data_tkeep_lsb_bin_in_data + c_tusertkeep_length ;
constant c_data_tlast_in_data           : integer := c_data_tstart_in_data+1;
constant c_tid_lsb_bit_in_data          : integer := (c_data_tlast_in_data+1);
 
constant c_tuser_lsb_bit_in_data        : integer := sel_a_b(g_use_tid,c_tid_lsb_bit_in_data+i_w00_axis.tid'length,c_tid_lsb_bit_in_data);
constant c_tdest_lsb_bit_in_data        : integer := sel_a_b(g_use_tuser,i_w00_axis.tuser'length+c_tuser_lsb_bit_in_data,c_tuser_lsb_bit_in_data);


signal meta_fifo_out_rdclk              : std_logic_vector(c_meta_width-1 downto 0);

signal start_c00_axis                   : t_axi_s_c_to_w(tdata(i_w00_axis.tdata'length-1 downto 0),tuser(i_w00_axis.tuser'length-1 downto 0),tid(i_w00_axis.tid'length-1 downto 0),tdest(i_w00_axis.tdest'length-1 downto 0),tstrb(i_w00_axis.tstrb'length-1 downto 0),tkeep(i_w00_axis.tkeep'length-1 downto 0));
signal tready_to_w00_axis               : std_logic;
signal start_gen_tready                 : std_logic;

signal meta_fifo_almostfull_wrclk       : std_logic;
signal data_fifo_almostfull_wrclk       : std_logic;
signal meta_fifo_empty_rdclk            : std_logic;
signal meta_fifo_rden_rdclk             : std_logic;
signal data_fifo_rden_rdclk             : std_logic;
signal data_fifo_empty_rdclk            : std_logic;
signal out_fifo_almost_full_cclk        : std_logic;
signal data_fifo_uf                     : std_logic;

constant c_data_lsb_bit_out_data        : integer := 0;
constant c_data_tstrb_lsb_bin_out_data  : integer := c_data_lsb_bit_out_data + i_w00_axis.tdata'length;
constant c_data_tkeep_lsb_bin_out_data  : integer := c_data_tstrb_lsb_bin_out_data + c_tusertkeep_length;
constant c_data_tstart_out_data         : integer := c_data_tkeep_lsb_bin_out_data + c_tusertkeep_length ;
constant c_data_tlast_out_data          : integer := c_data_tstart_out_data+1;
constant c_tid_lsb_bit_out_data         : integer := (c_data_tlast_out_data+1);
constant c_tuser_lsb_bit_out_data       : integer := c_tid_lsb_bit_out_data+i_w00_axis.tid'length;
constant c_tdest_lsb_bit_out_data       : integer := i_w00_axis.tuser'length+c_tuser_lsb_bit_out_data;
constant c_out_data_width               : integer := c_tdest_lsb_bit_out_data + i_w00_axis.tdest'length;

signal data_to_out_fifo_cclk            : std_logic_vector(c_out_data_width-1 downto 0);
alias data_to_out_fifo_tid              : std_logic_vector(i_w00_axis.tid'length-1 downto 0) is data_to_out_fifo_cclk(c_tuser_lsb_bit_out_data-1 downto c_tid_lsb_bit_out_data); -- @suppress "Unused declaration"
alias data_to_out_fifo_tuser            : std_logic_vector(i_w00_axis.tuser'length-1 downto 0) is data_to_out_fifo_cclk(c_tdest_lsb_bit_out_data-1 downto c_tuser_lsb_bit_out_data); -- @suppress "Unused declaration"
alias data_to_out_fifo_tdest            : std_logic_vector(i_w00_axis.tdest'length-1 downto 0) is data_to_out_fifo_cclk(c_out_data_width-1 downto c_tdest_lsb_bit_out_data); -- @suppress "Unused declaration"


signal out_fifo_wren_cclk               : std_logic;
signal out_data_cclk                    : std_logic_vector(c_out_data_width-1 downto 0);
signal out_fifo_read_cclk               : std_logic;
signal out_fifo_empty_cclk              : std_logic;

type t_read_state_machine is (idle,read_meta,read_packet);
signal read_sm_cclk                     : t_read_state_machine := idle;
signal packet_length_cclk               : unsigned(c_packet_length_width-1 downto 0);
signal wreset_d1                        : std_logic;
begin

-- First Let's make sure we have a start bit.
tstart_create_gen : if g_tstart_exists=false generate
  start_gen_inst : entity siriushdl.axis_start_packet_generator_1_0
    generic map(
      g_mask_until_tlast  => false
    )
    port map(
      i_axis_clk          => i_axis_wclk,
      i_axis_reset        => i_axis_wreset,
      i_w00_axis          => i_w00_axis,
      o_w00_axis          => open,
      o_c00_axis          => start_c00_axis,
      i_c00_axis.tready   => start_gen_tready
    );
  -- Without AXI back-pressure on the input (g_axi_mode_input=false) every valid word is
  -- written, whatever the ready flag says, so the start generator has to count every
  -- valid word too. Otherwise TSTART lands on the wrong word after the flag has been low.
  start_gen_tready  <= tready_to_w00_axis when g_axi_mode_input else '1';
  o_w00_axis.tready <= tready_to_w00_axis;
else generate
  -- we already have a start bit, so the input can just pass through!
  start_c00_axis    <= i_w00_axis;
  o_w00_axis.tready <= tready_to_w00_axis;
end generate;

-- Now we need to create the data fifo and meta fifo inputs
use_meta_fifo_gen : if g_use_meta_fifo generate
  tready_to_w00_axis <= '1' when meta_fifo_almostfull_wrclk='0' and data_fifo_almostfull_wrclk='0' else '0';
  
  prep_fifo_inputs : process(i_axis_wclk)
  begin
    if rising_edge(i_axis_wclk) then
      wreset_d1 <= i_axis_wreset;
      data_fifo_in(c_data_lsb_bit_in_data+i_w00_axis.tdata'length-1 downto c_data_lsb_bit_in_data)          <= start_c00_axis.tdata;
      data_fifo_in(c_data_tstrb_lsb_bin_in_data+c_tusertkeep_length-1 downto c_data_tstrb_lsb_bin_in_data)  <= start_c00_axis.tstrb;
      data_fifo_in(c_data_tkeep_lsb_bin_in_data+c_tusertkeep_length-1 downto c_data_tkeep_lsb_bin_in_data)  <= start_c00_axis.tkeep;
      data_fifo_in(c_data_tstart_in_data)                                                                   <= start_c00_axis.tstart;
      data_fifo_in(c_data_tlast_in_data)                                                                    <= start_c00_axis.tlast;
      if g_axi_mode_input then
        data_fifo_wren                                                                                      <= tready_to_w00_axis and start_c00_axis.tvalid;
      else
        data_fifo_wren                                                                                      <= start_c00_axis.tvalid;
      end if;

      if start_c00_axis.tvalid='1' and (tready_to_w00_axis='1' or g_axi_mode_input=false) then
        packet_len_count                                                                                    <= packet_len_count + 1;
      end if;
      if start_c00_axis.tstart='1' and start_c00_axis.tvalid='1' and (tready_to_w00_axis='1' or g_axi_mode_input=false)  then
        packet_len_count                                                                                    <= to_unsigned(2,packet_len_count'length);
        --latch these signals on a tstart they may not be written until tlast in "packet mode"
        if g_use_tid then
          meta_fifo_in(c_tid_lsb_bit_in_meta+i_w00_axis.tid'length-1 downto c_tid_lsb_bit_in_meta)          <= start_c00_axis.tid;
        end if;
        if g_use_tuser then
          meta_fifo_in(c_tuser_lsb_bit_in_meta+i_w00_axis.tuser'length-1 downto c_tuser_lsb_bit_in_meta)    <= start_c00_axis.tuser;
        end if;
        if g_use_tdest then
          meta_fifo_in(c_tdest_lsb_bit_in_meta+i_w00_axis.tdest'length-1 downto c_tdest_lsb_bit_in_meta)    <= start_c00_axis.tdest;
        end if;

      end if;
      
      if start_c00_axis.tstart='1' and start_c00_axis.tlast='1' then
        -- packet counter isn't valid yet, we need to mux in 1
        meta_fifo_in(c_packet_length_bit_in_meta+c_packet_length_width-1 downto c_packet_length_bit_in_meta) <= std_logic_vector(to_unsigned(1,packet_len_count'length));
      else
        --packet counter should be valid for this case, so just grab the packet_len count.
        meta_fifo_in(c_packet_length_bit_in_meta+c_packet_length_width-1 downto c_packet_length_bit_in_meta) <= std_logic_vector(packet_len_count);
      end if;
      if g_axi_mode_input then
        if g_packet_mode then
          meta_fifo_wren                                                                                    <= tready_to_w00_axis and start_c00_axis.tvalid and start_c00_axis.tlast;

        else
          meta_fifo_wren                                                                                    <= tready_to_w00_axis and start_c00_axis.tvalid and start_c00_axis.tstart;
        end if;
      else
        if g_packet_mode then
          meta_fifo_wren                                                                                    <= start_c00_axis.tvalid and start_c00_axis.tlast;                                                                      
        else
          meta_fifo_wren                                                                                    <= start_c00_axis.tvalid and start_c00_axis.tstart;
        end if;
      end if;

      data_fifo_in_d1                                                                                       <= data_fifo_in(c_data_width-1 downto 0);
      meta_fifo_in_d1                                                                                       <= meta_fifo_in(c_meta_width-1 downto 0);
      meta_fifo_wren_d1                                                                                     <= meta_fifo_wren;
      data_fifo_wren_d1                                                                                     <= data_fifo_wren;
      if wreset_d1='1' then
        data_fifo_wren                                                                                      <= '0';
        --data_fifo_wren_d1                                                                                   <= '0';
        --meta_fifo_wren_d1                                                                                   <= '0';
        meta_fifo_wren                                                                                      <= '0';
      end if;     
    end if;
  end process prep_fifo_inputs;
  assert g_meta_buffsize>(g_meta_almost_full_thresh+4) report "g_meta_buffsize must be at least 4 larger than g_meta_almost_full_thresh" severity failure;
  assert g_meta_almost_full_thresh>=8 report "Setting meta almost full below 8 could cause meta fifo overflows" severity warning;
  use_async_meta_fifo : if g_async_fifo generate
    meta_fifo_inst : entity siriushdl.fifo_async_1_0
      generic map(
        g_data_width              => meta_fifo_in_d1'length,
        g_pipe_width              => 1,
        g_size                    => g_meta_buffsize,
        g_show_ahead              => false,
        g_almost_empty_threshold  => 1,
        g_almost_full_threshold   => g_meta_buffsize-g_meta_almost_full_thresh
      )
      port map(
        i_wrclk                   => i_axis_wclk,
        i_wrreset                 => i_axis_wreset,
        i_wr_data                 => meta_fifo_in_d1,
        i_wren                    => meta_fifo_wren_d1,
        o_full_wrclk              => open,
        o_almost_full_wrclk       => meta_fifo_almostfull_wrclk,
        o_count_wrclk             => open,
        o_fifo_overflow_wrclk     => o_meta_fifo_ovf,
        i_rdclk                   => i_axis_cclk,
        i_rdreset                 => i_axis_creset,
        i_rden                    => meta_fifo_rden_rdclk,
        i_rd_pipe                 => "0",
        o_rd_data                 => meta_fifo_out_rdclk,
        o_rddata_valid            => meta_fifo_rdvalid_rdclk,
        o_rd_pipe                 => open,
        o_empty_rdclk             => meta_fifo_empty_rdclk,
        o_almost_empty_rdclk      => open,
        o_count_rdclk             => open,
        o_fifo_underflow          => o_meta_fifo_uf
      );
  else generate
    meta_fifo_inst : entity siriushdl.fifo_sync_1_0
      generic map(
        g_data_width              => meta_fifo_in_d1'length,
        g_pipe_width              => 1,
        g_size                    => g_meta_buffsize,
        g_show_ahead              => false,
        g_almost_empty_threshold  => 1,
        g_almost_full_threshold   => g_meta_buffsize-g_meta_almost_full_thresh
      )
      port map(
        i_clk                     => i_axis_wclk,
        i_reset                   => i_axis_wreset,
        i_wr_data                 => meta_fifo_in_d1,
        i_wren                    => meta_fifo_wren_d1,
        i_rden                    => meta_fifo_rden_rdclk,
        i_rd_pipe                 => "0",
        o_rd_data                 => meta_fifo_out_rdclk,
        o_rddata_valid            => meta_fifo_rdvalid_rdclk,
        o_rd_pipe                 => open,
        o_empty                   => meta_fifo_empty_rdclk,
        o_full                    => open,
        o_almost_empty            => open,
        o_almost_full             => meta_fifo_almostfull_wrclk,
        o_count                   => open,
        o_fifo_overflow           => o_meta_fifo_ovf,
        o_fifo_underflow          => o_meta_fifo_uf
      );
  end generate use_async_meta_fifo;
  
else generate
  o_meta_fifo_ovf  <= '0';
  o_meta_fifo_uf   <= '0';
  meta_fifo_empty_rdclk <= '0';  -- Meta fifo is always not empty to allow state machine to progress through packet modes
  tready_to_w00_axis <= '1' when data_fifo_almostfull_wrclk='0' else '0';  
  
  assert g_packet_mode = false report "Packet mode can only be used with Meta Fifo support" severity failure;
  -- when we aren't using the meta fifo place all data into the data fifo
  prep_fifo_inputs : process(i_axis_wclk)
  begin
    if rising_edge(i_axis_wclk) then
      wreset_d1 <= i_axis_wreset;
      data_fifo_in(c_data_lsb_bit_in_data+i_w00_axis.tdata'length-1 downto c_data_lsb_bit_in_data)          <= start_c00_axis.tdata;
      data_fifo_in(c_data_tstrb_lsb_bin_in_data+c_tusertkeep_length-1 downto c_data_tstrb_lsb_bin_in_data)  <= start_c00_axis.tstrb;
      data_fifo_in(c_data_tkeep_lsb_bin_in_data+c_tusertkeep_length-1 downto c_data_tkeep_lsb_bin_in_data)  <= start_c00_axis.tkeep;
      data_fifo_in(c_data_tstart_in_data)                                                                   <= start_c00_axis.tstart;
      data_fifo_in(c_data_tlast_in_data)                                                                    <= start_c00_axis.tlast;
      if g_axi_mode_input then
        data_fifo_wren                                                                                      <= tready_to_w00_axis and start_c00_axis.tvalid;
      else
        data_fifo_wren                                                                                      <= start_c00_axis.tvalid;
      end if;
      if g_use_tid then
        data_fifo_in(c_tid_lsb_bit_in_data+i_w00_axis.tid'length-1 downto c_tid_lsb_bit_in_data)            <= start_c00_axis.tid;
      end if;
      if g_use_tuser then
        data_fifo_in(c_tuser_lsb_bit_in_data+i_w00_axis.tuser'length-1 downto c_tuser_lsb_bit_in_data)      <= start_c00_axis.tuser;
      end if;
      if g_use_tdest then
        data_fifo_in(c_tdest_lsb_bit_in_data+i_w00_axis.tdest'length-1 downto c_tdest_lsb_bit_in_data)      <= start_c00_axis.tdest;
      end if;

      data_fifo_in_d1                                                                                       <= data_fifo_in(c_data_width-1 downto 0);
      data_fifo_wren_d1                                                                                     <= data_fifo_wren;   
      if wreset_d1='1' then
        data_fifo_wren                                                                                      <= '0';
        --data_fifo_wren_d1                                                                                   <= '0';
      end if;
    end if;
  end process prep_fifo_inputs;    

end generate use_meta_fifo_gen;
assert g_data_buffsize>(g_data_almost_full_thresh+8) report "g_data_buffsize must be at least 8 larger than g_data_almost_full_thresh" severity failure;
assert g_data_almost_full_thresh>=8 report "Setting Data almost full below 8 could cause Data fifo overflows" severity warning;
use_async_data_fifo : if g_async_fifo generate

  data_fifo_inst : entity siriushdl.fifo_async_1_0
    generic map(
      g_data_width              => data_fifo_in_d1'length,
      g_pipe_width              => 1,
      g_size                    => g_data_buffsize,
      g_show_ahead              => false,
      g_almost_empty_threshold  => 1,
      g_almost_full_threshold   => g_data_buffsize-g_data_almost_full_thresh
    )
    port map(
      i_wrclk                   => i_axis_wclk,
      i_wrreset                 => i_axis_wreset,
      i_wr_data                 => data_fifo_in_d1,
      i_wren                    => data_fifo_wren_d1,
      o_full_wrclk              => open,
      o_almost_full_wrclk       => data_fifo_almostfull_wrclk,
      o_count_wrclk             => open,
      o_fifo_overflow_wrclk     => o_data_fifo_ovf,
      i_rdclk                   => i_axis_cclk,
      i_rdreset                 => i_axis_creset,
      i_rden                    => data_fifo_rden_rdclk,
      i_rd_pipe                 => "0",
      o_rd_data                 => data_fifo_out_rdclk,
      o_rddata_valid            => data_fifo_rd_valid,
      o_rd_pipe                 => open,
      o_empty_rdclk             => data_fifo_empty_rdclk,
      o_almost_empty_rdclk      => open,
      o_count_rdclk             => open,
      o_fifo_underflow          => data_fifo_uf
    );
else generate
  assert g_meta_buffsize>=4 report "Meta Buffer must be at least 4 deep" severity failure;
  data_fifo_inst : entity siriushdl.fifo_sync_1_0
    generic map(
      g_data_width              => data_fifo_in_d1'length,
      g_pipe_width              => 1,
      g_size                    => g_data_buffsize,
      g_show_ahead              => false,
      g_almost_empty_threshold  => 1,
      g_almost_full_threshold   => g_data_buffsize-g_data_almost_full_thresh
    )
    port map(
      i_clk                     => i_axis_wclk,
      i_reset                   => i_axis_wreset,
      i_wr_data                 => data_fifo_in_d1,
      i_wren                    => data_fifo_wren_d1,
      i_rden                    => data_fifo_rden_rdclk,
      i_rd_pipe                 => "0",
      o_rd_data                 => data_fifo_out_rdclk,
      o_rddata_valid            => data_fifo_rd_valid,
      o_rd_pipe                 => open,
      o_empty                   => data_fifo_empty_rdclk,
      o_full                    => open,
      o_almost_empty            => open,
      o_almost_full             => data_fifo_almostfull_wrclk,
      o_count                   => open,
      o_fifo_overflow           => o_data_fifo_ovf,
      o_fifo_underflow          => data_fifo_uf
    );
end generate use_async_data_fifo;

read_logic_packet_mode : if g_packet_mode generate
  o_data_fifo_uf <= data_fifo_uf; -- pass the underflow in packet mode
  read_state_machine_proc: process (i_axis_cclk)
  -- When operating in packet mode we do the following
  -- 1) Wait for a meta fifo word
  -- 2) Read the Meta fifo word
  -- 3) Cache off the Tuser/Tdest/Tid bits as appropriate for the output
  -- 4) Read the length of the packet from the Data packet, with pauses if necessary if the output fifo is not ready (eg too full)
  -- 5) Repeat from step #1 to read more packets
  --
  -- During a packet read reading must be continous to meet packet efficiency requirements for some uses of this block
  -- Between packets a short (< 8 cycle) break may be needed to read the meta fifo word again.
  begin
    if rising_edge(i_axis_cclk) then
      meta_fifo_rden_rdclk    <= '0';
      case read_sm_cclk is
        when idle =>
          -- ready to read a new packet
          
          if meta_fifo_empty_rdclk='0' and i_read_packet='1' then
            meta_fifo_rden_rdclk  <= '1';
            read_sm_cclk          <= read_meta;
          end if;
        when read_meta =>
          if meta_fifo_rdvalid_rdclk='1' then
            read_sm_cclk          <= read_packet;
            if g_use_tuser then
              -- Tuser is in the data fifo, grab it
              data_to_out_fifo_cclk(c_tdest_lsb_bit_out_data-1 downto c_tuser_lsb_bit_out_data) <= meta_fifo_out_rdclk(c_tuser_lsb_bit_in_meta+o_c00_axis.tuser'length-1 downto c_tuser_lsb_bit_in_meta);
            else
              data_to_out_fifo_cclk(c_tdest_lsb_bit_out_data-1 downto c_tuser_lsb_bit_out_data) <= (others => '0'); -- Zero out Tuser
            end if;
            if g_use_tid then
              -- Tid is in the data fifo, grab it
              data_to_out_fifo_cclk(c_tuser_lsb_bit_out_data-1 downto c_tid_lsb_bit_out_data) <= meta_fifo_out_rdclk(c_tid_lsb_bit_in_meta+o_c00_axis.tid'length-1 downto c_tid_lsb_bit_in_meta);
            else
              data_to_out_fifo_cclk(c_tuser_lsb_bit_out_data-1 downto c_tid_lsb_bit_out_data) <= (others => '0'); -- Zero out Tid
            end if;        
            if g_use_tdest then
              -- Tid is in the data fifo, grab it
              data_to_out_fifo_cclk(c_out_data_width-1 downto c_tdest_lsb_bit_out_data) <= meta_fifo_out_rdclk(c_tdest_lsb_bit_in_meta+o_c00_axis.tdest'length-1 downto c_tdest_lsb_bit_in_meta);
            else
              data_to_out_fifo_cclk(c_out_data_width-1 downto c_tdest_lsb_bit_out_data) <= (others => '0'); -- Zero out Tid
            end if;   
            packet_length_cclk    <= unsigned(meta_fifo_out_rdclk(c_packet_length_bit_in_meta+packet_length_cclk'length-1 downto c_packet_length_bit_in_meta));
          end if;
        when read_packet =>
          -- default to reading whenever there is data and the output fifo isn't full
          if data_fifo_empty_rdclk='0' and out_fifo_almost_full_cclk='0' then
            data_fifo_rden_rdclk <= '1';
            packet_length_cclk   <= packet_length_cclk-1;
          else
            data_fifo_rden_rdclk <= '0';
          end if;
          if packet_length_cclk=0 then
            -- finished reading
            data_fifo_rden_rdclk  <= '0';
            read_sm_cclk          <= idle;
          end if;
      end case;
      -- pipeline through the data from the data fifo and write into the output fifo
      data_to_out_fifo_cclk(c_data_tlast_out_data downto c_data_lsb_bit_out_data) <= data_fifo_out_rdclk(c_data_tlast_out_data downto c_data_lsb_bit_out_data); --grab Tlast, tstart, tkeep, tstrb and tdata which are always in the main fifo!
      out_fifo_wren_cclk  <= data_fifo_rd_valid;

      if i_axis_creset='1' then
        data_fifo_rden_rdclk  <= '0';
        out_fifo_wren_cclk    <= '0';
        read_sm_cclk          <= idle;
        meta_fifo_rden_rdclk  <= '0';
        packet_length_cclk    <= (others => '0');
      end if;
    end if;
  end process read_state_machine_proc;
else generate
  o_data_fifo_uf <= '0'; -- Because of the pipelining on data_fifo_empty, underflows are expected in this mode and don't indicate an error.

  -- when not in packet mode we could be operating in two modes
  -- In Meta fifo mode:
  -- we read the data fifo, as quickly as required to fill the output fifo
  -- when we detect the start of a packet, we also read the the meta fifo.
  -- By pipelining the main data path several clocks, we gain the time-line to read the meta data.
  -- When not in meta fifo mode, the meta fifo read is skipped, and therefore data can proceed directly to the the output fifo.
  -- Data will then be written into a simple dualport memory implemented in MLAB.  This should allow 
  read_pipeline : process (i_axis_cclk)
  begin
    if rising_edge(i_axis_cclk) then
      if data_fifo_empty_rdclk='0' and out_fifo_almost_full_cclk='0' then -- only read if there is data to read and the out fifo also has space.
        data_fifo_rden_rdclk <= '1';
      else
        data_fifo_rden_rdclk <= '0';
      end if;
      
      if g_use_meta_fifo then
        -- We are in the meta mode....
        meta_fifo_rden_rdclk    <= data_fifo_rd_valid and data_fifo_out_rdclk(c_data_tstart_in_data);  -- when start is high and the data fifo rd occurs.  read the meta fifo
        
        -- this assumes the read pipe delay of the meta fifo is 3 clocks.
        data_fifo_out_rdclk_d1  <= data_fifo_out_rdclk;
        data_fifo_out_rdclk_d2  <= data_fifo_out_rdclk_d1;
        data_fifo_out_rdclk_d3  <= data_fifo_out_rdclk_d2;
        data_fifo_out_rdclk_d4  <= data_fifo_out_rdclk_d3;
        data_fifo_rd_valid_d1   <= data_fifo_rd_valid;
        data_fifo_rd_valid_d2   <= data_fifo_rd_valid_d1;
        data_fifo_rd_valid_d3   <= data_fifo_rd_valid_d2;
        data_fifo_rd_valid_d4   <= data_fifo_rd_valid_d3;
        data_to_out_fifo_cclk(c_data_tlast_out_data downto c_data_lsb_bit_out_data) <= data_fifo_out_rdclk_d4(c_data_tlast_out_data downto c_data_lsb_bit_out_data); --grab Tlast, tstart, tkeep, tstrb and tdata which are always in the main fifo!
        if g_use_tuser then
          -- Tuser is in the data fifo, grab it
          data_to_out_fifo_cclk(c_tdest_lsb_bit_out_data-1 downto c_tuser_lsb_bit_out_data) <= meta_fifo_out_rdclk(c_tuser_lsb_bit_in_meta+o_c00_axis.tuser'length-1 downto c_tuser_lsb_bit_in_meta);
        else
          data_to_out_fifo_cclk(c_tdest_lsb_bit_out_data-1 downto c_tuser_lsb_bit_out_data) <= (others => '0'); -- Zero out Tuser
        end if;
        if g_use_tid then
          -- Tid is in the data fifo, grab it
          data_to_out_fifo_cclk(c_tuser_lsb_bit_out_data-1 downto c_tid_lsb_bit_out_data) <= meta_fifo_out_rdclk(c_tid_lsb_bit_in_meta+o_c00_axis.tid'length-1 downto c_tid_lsb_bit_in_meta);
        else
          data_to_out_fifo_cclk(c_tuser_lsb_bit_out_data-1 downto c_tid_lsb_bit_out_data) <= (others => '0'); -- Zero out Tid
        end if;        
        if g_use_tdest then
          -- Tid is in the data fifo, grab it
          data_to_out_fifo_cclk(c_out_data_width-1 downto c_tdest_lsb_bit_out_data) <= meta_fifo_out_rdclk(c_tdest_lsb_bit_in_meta+o_c00_axis.tdest'length-1 downto c_tdest_lsb_bit_in_meta);
        else
          data_to_out_fifo_cclk(c_out_data_width-1 downto c_tdest_lsb_bit_out_data) <= (others => '0'); -- Zero out Tid
        end if; 
        out_fifo_wren_cclk  <= data_fifo_rd_valid_d4;

      else
        -- all of the packet we need is in the data packet!
        -- this pipe stage technically isn't necessary
        data_to_out_fifo_cclk(c_data_tlast_out_data downto c_data_lsb_bit_out_data) <= data_fifo_out_rdclk(c_data_tlast_out_data downto c_data_lsb_bit_out_data); --grab Tlast, tstart, tkeep, tstrb and tdata which are always in the main fifo!
        if g_use_tuser then
          -- Tuser is in the data fifo, grab it
          data_to_out_fifo_cclk(c_tdest_lsb_bit_out_data-1 downto c_tuser_lsb_bit_out_data) <= data_fifo_out_rdclk(c_tuser_lsb_bit_in_data+o_c00_axis.tuser'length-1 downto c_tuser_lsb_bit_in_data);
        else
          data_to_out_fifo_cclk(c_tdest_lsb_bit_out_data-1 downto c_tuser_lsb_bit_out_data) <= (others => '0'); -- Zero out Tuser
        end if;
        if g_use_tid then
          -- Tid is in the data fifo, grab it
          data_to_out_fifo_cclk(c_tuser_lsb_bit_out_data-1 downto c_tid_lsb_bit_out_data) <= data_fifo_out_rdclk(c_tid_lsb_bit_in_data+o_c00_axis.tid'length-1 downto c_tid_lsb_bit_in_data);
        else
          data_to_out_fifo_cclk(c_tuser_lsb_bit_out_data-1 downto c_tid_lsb_bit_out_data) <= (others => '0'); -- Zero out Tid
        end if;        
        if g_use_tdest then
          -- Tid is in the data fifo, grab it
          data_to_out_fifo_cclk(c_out_data_width-1 downto c_tdest_lsb_bit_out_data) <= data_fifo_out_rdclk(c_tdest_lsb_bit_in_data+o_c00_axis.tdest'length-1 downto c_tdest_lsb_bit_in_data);
        else
          data_to_out_fifo_cclk(c_out_data_width-1 downto c_tdest_lsb_bit_out_data) <= (others => '0'); -- Zero out Tdest
        end if; 
        out_fifo_wren_cclk      <= data_fifo_rd_valid;
      end if;
      if i_axis_creset='1' then
        data_fifo_rden_rdclk    <= '0';
        data_fifo_rd_valid_d1   <= data_fifo_rd_valid;
        data_fifo_rd_valid_d2   <= data_fifo_rd_valid_d1;
        data_fifo_rd_valid_d3   <= data_fifo_rd_valid_d2;
        data_fifo_rd_valid_d4   <= data_fifo_rd_valid_d3;
        meta_fifo_rden_rdclk    <= '0';
        out_fifo_wren_cclk      <= '0';
      end if;
    end if;
  end process read_pipeline;
end generate read_logic_packet_mode;

use_skid_buff : if g_axi_mode_output generate
  out_fifo_read_cclk <= '0' when out_fifo_empty_cclk='1' else i_c00_axis.tready;
  o_c00_axis.tdata <= out_data_cclk(c_data_tstrb_lsb_bin_out_data-1 downto c_data_lsb_bit_out_data);
  o_c00_axis.tstrb <= out_data_cclk(c_data_tkeep_lsb_bin_out_data-1 downto c_data_tstrb_lsb_bin_out_data);
  o_c00_axis.tkeep <= out_data_cclk(c_data_tstart_out_data-1 downto c_data_tkeep_lsb_bin_out_data);
  o_c00_axis.tstart<= out_data_cclk(c_data_tstart_out_data);
  o_c00_axis.tlast <= out_data_cclk(c_data_tlast_out_data);
  o_c00_axis.tid   <= out_data_cclk(c_tuser_lsb_bit_out_data-1 downto c_tid_lsb_bit_out_data);
  o_c00_axis.tuser <= out_data_cclk(c_tdest_lsb_bit_out_data-1 downto c_tuser_lsb_bit_out_data);
  o_c00_axis.tdest <= out_data_cclk(c_out_data_width-1 downto c_tdest_lsb_bit_out_data);
  o_c00_axis.tvalid<= not out_fifo_empty_cclk;


  -- The SiriusHDL FIFO adds substantial pipelining to the cern core
  -- For this "skid-buffer" application to allow for true show-ahead
  -- we need lower latenct, so deliberately use the cern core directly
  -- This should always target distributed or MLAB ram given it's size.
  outfifo_inst : entity cern_general_cores.inferred_sync_fifo
    generic map(
      g_data_width             => data_to_out_fifo_cclk'length,
      g_size                   => 32,
      g_show_ahead             => true,
      g_show_ahead_legacy_mode => false,
      g_with_empty             => true,
      g_with_full              => false,
      g_with_almost_empty      => false,
      g_with_almost_full       => true,
      g_with_count             => false,
      g_almost_empty_threshold => 0,
      g_almost_full_threshold  => 12,
      g_register_flag_outputs  => false,
      g_memory_implementation_hint => "auto"
    ) 
    port map(
      rst_n_i                  => not(i_axis_creset),
      clk_i                    => i_axis_cclk,
      d_i                      => data_to_out_fifo_cclk,
      we_i                     => out_fifo_wren_cclk,
      q_o                      => out_data_cclk,
      rd_i                     => out_fifo_read_cclk,
      empty_o                  => out_fifo_empty_cclk,
      full_o                   => o_out_fifo_ovf,
      almost_empty_o           => open,
      almost_full_o            => out_fifo_almost_full_cclk,
      count_o                  => open
    ) ;
end generate use_skid_buff;

no_skid_buffer : if not(g_axi_mode_output) generate
  o_out_fifo_ovf <= '0';
  nobuf_out_proc : process (i_axis_cclk)
  begin
    if rising_edge(i_axis_cclk) then
      o_c00_axis.tdata <= data_to_out_fifo_cclk(c_data_tstrb_lsb_bin_out_data-1 downto c_data_lsb_bit_out_data);
      o_c00_axis.tstrb <= data_to_out_fifo_cclk(c_data_tkeep_lsb_bin_out_data-1 downto c_data_tstrb_lsb_bin_out_data);
      o_c00_axis.tkeep <= data_to_out_fifo_cclk(c_data_tstart_out_data-1 downto c_data_tkeep_lsb_bin_out_data);
      o_c00_axis.tstart<= data_to_out_fifo_cclk(c_data_tstart_out_data);
      o_c00_axis.tlast <= data_to_out_fifo_cclk(c_data_tlast_out_data);
      o_c00_axis.tid   <= data_to_out_fifo_cclk(c_tuser_lsb_bit_out_data-1 downto c_tid_lsb_bit_out_data);
      o_c00_axis.tuser <= data_to_out_fifo_cclk(c_tdest_lsb_bit_out_data-1 downto c_tuser_lsb_bit_out_data);
      o_c00_axis.tdest <= data_to_out_fifo_cclk(c_out_data_width-1 downto c_tdest_lsb_bit_out_data);
      o_c00_axis.tvalid<= out_fifo_wren_cclk;

      -- use the almost full connected to the tready to control the block ram fifo reading
      out_fifo_almost_full_cclk <= not i_c00_axis.tready;
    end if;
  end process nobuf_out_proc;


end generate no_skid_buffer;

  
end axis_buffer_1_0_arch;
