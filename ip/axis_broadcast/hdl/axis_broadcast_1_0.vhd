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
-- Copyright NRAO 6/27/2024
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use IEEE.math_real.all;
library cern_general_cores;

library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;
library wb2axip;

entity axis_broadcast_1_0 is
  generic(
    g_num_ctrl_ports                : natural := 2  
  );
  port(

    i_clk                           : in  std_logic;
    i_reset                         : in  std_logic;
    
    -- Worker (from controller)
    i_worker_axis_c_to_w            : in t_axi_s_c_to_w;
    o_worker_axis_w_to_c            : out t_axi_s_w_to_c;
    -- Controller (to workers)

    o_ctrl_axis_c_to_w              : out t_array_axi_s_c_to_w(g_num_ctrl_ports-1 downto 0);
    i_ctrl_axis_w_to_c              : in t_array_axi_s_w_to_c(g_num_ctrl_ports-1 downto 0)
  );
end entity axis_broadcast_1_0;

architecture axis_broadcast_1_0_arch of axis_broadcast_1_0 is
-- The broadcast block needs to be expanded to support tid/tdest/tuser/etc
constant c_tdata_start      : integer := 0;
constant c_tdest_start      : integer := c_tdata_start  + i_worker_axis_c_to_w.tdata'length;
constant c_tid_start        : integer := c_tdest_start  + i_worker_axis_c_to_w.tdest'length;
constant c_tkeep_start      : integer := c_tid_start    + i_worker_axis_c_to_w.tid'length;
constant c_tlast_start      : integer := c_tkeep_start  + i_worker_axis_c_to_w.tkeep'length;
constant c_tstart_start     : integer := c_tlast_start  + 1;
constant c_tstrb_start      : integer := c_tstart_start + 1;
constant c_tuser_start      : integer := c_tstrb_start  + i_worker_axis_c_to_w.tstrb'length;
constant c_axis_width       : integer := c_tuser_start  + i_worker_axis_c_to_w.tuser'length;

constant c_tdata_end        : integer := c_tdest_start-1;
constant c_tdest_end        : integer := c_tid_start-1;
constant c_tid_end          : integer := c_tkeep_start-1;
constant c_tkeep_end        : integer := c_tlast_start-1;
constant c_tstrb_end        : integer := c_tuser_start-1;
constant C_tuser_end        : integer := c_axis_width-1;


signal S_AXIS_TDATA         : std_logic_vector(c_axis_width-1 downto 0);
signal areset_n             : std_logic;
signal M_AXIS_TVALID        : std_logic_Vector(g_num_ctrl_ports-1 downto 0);
signal M_AXIS_TREADY        : std_logic_Vector(g_num_ctrl_ports-1 downto 0);
signal M_AXIS_TDATA         : std_logic_vector((c_axis_width * g_num_ctrl_ports)-1 downto 0);

component axisbroadcast
	generic(
		C_AXIS_DATA_WIDTH : integer;
		NM                : integer;
		LGFIFO            : integer
	);
	port(
		S_AXI_ACLK    : in  std_logic;
		S_AXI_ARESETN : in  std_logic;
		S_AXIS_TVALID : in  std_logic;
		S_AXIS_TREADY : out std_logic;
		S_AXIS_TDATA  : in  std_logic_vector;
		M_AXIS_TVALID : out std_logic_vector;
		M_AXIS_TREADY : in  std_logic_vector;
		M_AXIS_TDATA  : out std_logic_vector
	);
end component axisbroadcast;
begin
areset_n <= not i_reset;


S_AXIS_TDATA <= i_worker_axis_c_to_w.tuser & i_worker_axis_c_to_w.tstrb & i_worker_axis_c_to_w.tstart & i_worker_axis_c_to_w.tlast & i_worker_axis_c_to_w.tkeep & i_worker_axis_c_to_w.tid & i_worker_axis_c_to_w.tdest & i_worker_axis_c_to_w.tdata;

axi_broadcast_inst : component axisbroadcast
  generic map(
    C_AXIS_DATA_WIDTH => c_axis_width,
    NM                => g_num_ctrl_ports,
    LGFIFO            => 4
  )
  port map(
    S_AXI_ACLK    => i_clk,
    S_AXI_ARESETN => areset_n,
    S_AXIS_TVALID => i_worker_axis_c_to_w.tvalid,
    S_AXIS_TREADY => o_worker_axis_w_to_c.tready,
    S_AXIS_TDATA  => S_AXIS_TDATA,
    M_AXIS_TVALID => M_AXIS_TVALID,
    M_AXIS_TREADY => M_AXIS_TREADY,
    M_AXIS_TDATA  => M_AXIS_TDATA
  );

gen_out_struct : for idx in 0 to (g_num_ctrl_ports-1) generate
begin
  M_AXIS_TREADY(idx)              <= i_ctrl_axis_w_to_c(idx).tready;
  o_ctrl_axis_c_to_w(idx).tvalid  <= M_AXIS_TVALID(idx);
  o_ctrl_axis_c_to_w(idx).tdata   <= M_AXIS_TDATA((idx*c_axis_width)+c_tdata_end downto (idx*c_axis_width)+c_tdata_start);
  o_ctrl_axis_c_to_w(idx).tdest   <= M_AXIS_TDATA((idx*c_axis_width)+c_tdest_end downto (idx*c_axis_width)+c_tdest_start);
  o_ctrl_axis_c_to_w(idx).tid     <= M_AXIS_TDATA((idx*c_axis_width)+c_tid_end downto (idx*c_axis_width)+c_tid_start);
  o_ctrl_axis_c_to_w(idx).tkeep   <= M_AXIS_TDATA((idx*c_axis_width)+c_tkeep_end downto (idx*c_axis_width)+c_tkeep_start);
  o_ctrl_axis_c_to_w(idx).tlast   <= M_AXIS_TDATA((idx*c_axis_width)+c_tlast_start);
  o_ctrl_axis_c_to_w(idx).tstart  <= M_AXIS_TDATA((idx*c_axis_width)+c_tstart_start);
  o_ctrl_axis_c_to_w(idx).tstrb   <= M_AXIS_TDATA((idx*c_axis_width)+c_tstrb_end downto (idx*c_axis_width)+c_tstrb_start);
  o_ctrl_axis_c_to_w(idx).tuser   <= M_AXIS_TDATA((idx*c_axis_width)+C_tuser_end downto (idx*c_axis_width)+c_tuser_start);
end generate gen_out_struct;


    


end architecture axis_broadcast_1_0_arch;