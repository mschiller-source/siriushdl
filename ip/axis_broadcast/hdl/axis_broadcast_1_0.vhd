--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  axis_broadcast_1_0
-- Created by: Matthew Schiller
-- Created on: June 27, 2024
-- Description: AXIS_Broadcast Block, takes 1 axi stream in broadcasts to N out axi streams
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use IEEE.math_real.all;
library cern_general_cores;

library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;


entity axis_broadcast_1_0 is
  generic(
    g_data_buffersize               : integer_array := (0=>64,1=>64);
    g_meta_buffersize               : integer_array := (0=>32,1=>32);
    g_num_ctrl_ports                : natural := 2;
    g_change_encont_on_tstart       : boolean := true;
    g_max_packet_size               : natural := 8192;
    g_use_tid                       : boolean := false;  -- buffer the TID signal through the buffer when true; when false TID will be set to 0 on the output o_c00_axis
    g_use_tuser                     : boolean := false;  -- when true: buffer the TUSER signal through the buffer, when false TUSER will be dropped and be set to 0 on the output o_c00_axis
    g_use_tdest                     : boolean := false  -- when true: buffer the TDEST signal through the buffer, when false TDEST will be dropped and be set to 0 on the output o_c00_axis  
  );
  port(

    i_clk                           : in  std_logic;
    i_reset                         : in  std_logic;
    
    -- Worker (from controller)
    i_worker_axis_c_to_w            : in t_axi_s_c_to_w;
    o_worker_axis_w_to_c            : out t_axi_s_w_to_c;
    -- Controller (to workers)
    i_enable_controller             : in std_logic_vector(g_num_ctrl_ports-1 downto 0) := (others => '1');



    i_ctrl_clk                      : in std_logic_vector(g_num_ctrl_ports-1 downto 0);
    i_ctrl_reset                    : in std_logic_vector(g_num_ctrl_ports-1 downto 0);
    o_ctrl_axis_c_to_w              : out t_array_axi_s_c_to_w(g_num_ctrl_ports-1 downto 0);
    i_ctrl_axis_w_to_c              : in t_array_axi_s_w_to_c(g_num_ctrl_ports-1 downto 0);


    o_meta_fifo_ovf                 : out std_logic_vector(g_num_ctrl_ports-1 downto 0);  -- Meta fifo overflow flag  on wclk
    o_data_fifo_ovf                 : out std_logic_vector(g_num_ctrl_ports-1 downto 0);  -- Data fifo overflow flag  on wclk
    o_out_fifo_ovf                  : out std_logic_vector(g_num_ctrl_ports-1 downto 0);   -- Out fifo overflow flag  on cclk
    o_data_fifo_uf                  : out std_logic_vector(g_num_ctrl_ports-1 downto 0);   -- Data fifo underflow on cclk
    o_meta_fifo_uf                  : out std_logic_vector(g_num_ctrl_ports-1 downto 0)   -- Meta fifo underflow on cclk

  );
end entity axis_broadcast_1_0;

architecture axis_broadcast_1_0_arch of axis_broadcast_1_0 is
signal w00_axis_w_to_c              : t_array_axi_s_w_to_c(g_num_ctrl_ports-1 downto 0);
signal w00_axis_w_to_c_d1           : t_array_axi_s_w_to_c(g_num_ctrl_ports-1 downto 0); 
signal w00_axis_c_to_w_d1           : t_array_axi_s_c_to_w(g_num_ctrl_ports-1 downto 0)(tdata(i_worker_axis_c_to_w.tdata'length-1 downto 0),tuser(i_worker_axis_c_to_w.tuser'length-1 downto 0),tid(i_worker_axis_c_to_w.tid'length-1 downto 0),tdest(i_worker_axis_c_to_w.tdest'length-1 downto 0),tstrb(i_worker_axis_c_to_w.tstrb'length-1 downto 0),tkeep(i_worker_axis_c_to_w.tkeep'length-1 downto 0));
signal w00_axis_c_to_w              : t_array_axi_s_c_to_w(g_num_ctrl_ports-1 downto 0)(tdata(i_worker_axis_c_to_w.tdata'length-1 downto 0),tuser(i_worker_axis_c_to_w.tuser'length-1 downto 0),tid(i_worker_axis_c_to_w.tid'length-1 downto 0),tdest(i_worker_axis_c_to_w.tdest'length-1 downto 0),tstrb(i_worker_axis_c_to_w.tstrb'length-1 downto 0),tkeep(i_worker_axis_c_to_w.tkeep'length-1 downto 0));
signal tready_int                   : std_logic;
signal worker_axis_c_to_w           : t_axi_s_c_to_w(tdata(i_worker_axis_c_to_w.tdata'length-1 downto 0),tuser(i_worker_axis_c_to_w.tuser'length-1 downto 0),tid(i_worker_axis_c_to_w.tid'length-1 downto 0),tdest(i_worker_axis_c_to_w.tdest'length-1 downto 0),tstrb(i_worker_axis_c_to_w.tstrb'length-1 downto 0),tkeep(i_worker_axis_c_to_w.tkeep'length-1 downto 0));
signal worker_axis_w_to_c           : t_axi_s_w_to_c;
signal latch_enable_controller      : std_logic_vector(g_num_ctrl_ports-1 downto 0);

begin
worker_axis_w_to_c.tready <= tready_int;

gen_tstart_insert: if g_change_encont_on_tstart generate
begin
  tstart_insert_inst : entity work.axis_start_packet_generator_1_0
    generic map(
      g_mask_until_tlast => false
    )
    port map(
      i_axis_clk   => i_clk,
      i_axis_reset => i_reset,
      i_w00_axis   => i_worker_axis_c_to_w,
      o_w00_axis   => o_worker_axis_w_to_c,
      o_c00_axis   => worker_axis_c_to_w,
      i_c00_axis   => worker_axis_w_to_c
    );
    latch_enable : process (i_clk)
    begin
      if rising_edge(i_clk) then
        if worker_axis_c_to_w.tvalid='1' and tready_int='1' and worker_axis_c_to_w.tstart='1' then
          latch_enable_controller <= i_enable_controller;
        end if;
      end if;
    end process latch_enable;
else generate
begin
  worker_axis_c_to_w      <= i_worker_axis_c_to_w;
  o_worker_axis_w_to_c    <= worker_axis_w_to_c;
  latch_enable_controller <= i_enable_controller; -- this will have the effect of passing changing destinations on command, but could corrupt packets if enable_controller is dynamic.
end generate gen_tstart_insert;


w00_axis_c_to_w_proc : process (tready_int,worker_axis_c_to_w,i_enable_controller,latch_enable_controller)
begin
  
  for idx in 0 to (g_num_ctrl_ports-1) loop
    w00_axis_c_to_w(idx)          <= worker_axis_c_to_w;
    w00_axis_c_to_w(idx).tvalid   <= worker_axis_c_to_w.tvalid and tready_int and (((not worker_axis_c_to_w.tstart) and latch_enable_controller(idx)) or (i_enable_controller(idx) and worker_axis_c_to_w.tstart));
  end loop;
end process w00_axis_c_to_w_proc;



tready_proc : process(w00_axis_w_to_c_d1,i_enable_controller)
Begin
  tready_int  <= '1';
  for idx in 0 to (g_num_ctrl_ports-1) loop
    if w00_axis_w_to_c_d1(idx).tready='0' and i_enable_controller(idx)='1' then 
      tready_int <= '0';
    end if;
  end loop;
end process tready_proc;

proc_input : process (i_clk)
begin
  if rising_edge(i_clk) then
    w00_axis_c_to_w_d1  <= w00_axis_c_to_w;
    w00_axis_w_to_c_d1  <= w00_axis_w_to_c;
  end if;
end process proc_input;



buffer_gen : for idx in 0 to g_num_ctrl_ports-1 generate
begin

  buf_inst : entity siriushdl.axis_buffer_1_0
    generic map(
      g_data_buffsize           => g_data_buffersize(idx),
      g_meta_buffsize           => g_meta_buffersize(idx),
      g_data_almost_full_thresh => 32,
      g_meta_almost_full_thresh => 8,
      g_axi_mode_input          => false,
      g_axi_mode_output         => True,
      g_tstart_exists           => false,
      g_packet_mode             => false,
      g_max_packet_size         => g_max_packet_size,
      g_use_meta_fifo           => true,
      g_use_tid                 => g_use_tid,
      g_use_tuser               => g_use_tuser,
      g_use_tdest               => g_use_tdest,
      g_async_fifo              => true
    )
    port map(
      i_axis_wclk     => i_clk,
      i_axis_wreset   => i_reset,
      i_w00_axis      => w00_axis_c_to_w_d1(idx),
      o_w00_axis      => w00_axis_w_to_c(idx),
      o_meta_fifo_ovf => o_meta_fifo_ovf(idx),
      o_data_fifo_ovf => o_data_fifo_ovf(idx),
      i_axis_cclk     => i_ctrl_clk(idx),
      i_axis_creset   => i_ctrl_reset(idx),
      o_c00_axis      => o_ctrl_axis_c_to_w(idx),
      i_c00_axis      => i_ctrl_axis_w_to_c(idx),
      o_out_fifo_ovf  => o_out_fifo_ovf(idx),
      o_data_fifo_uf  => o_data_fifo_uf(idx),
      o_meta_fifo_uf  => o_meta_fifo_uf(idx),
      i_read_packet   => '1'
    );
  
end generate buffer_gen;




end architecture axis_broadcast_1_0_arch;