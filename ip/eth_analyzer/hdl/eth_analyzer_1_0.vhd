--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- Advanced statistics gathering for flows
--------------------------------------------------------------------------------
-- Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

library siriushdl;
  use siriushdl.seg_bus_package_common.all;

entity ingress_port_1_0 is
  generic(
    g_ing_port_id          : natural;
    g_num_egr_ports        : natural;
    g_max_frame_size_bytes : natural;
    g_min_frame_size_bytes : natural
  );
  port(
    i_clk                   : in  std_logic;
    i_rst                   : in  std_logic;

    -- Source
    i_src_seg_bus_if        : in  seg_bus_if_record;
    i_src_pkt_abort         : in  std_logic_vector(num_segs-1 downto 0);
    i_src_pkt_meta_valid    : in  std_logic;
    i_src_pkt_meta_fwd_meth : in  std_logic_vector(c_pkt_attr_record_null.fwd_meth'range);
    i_src_pkt_meta_egr_port : in  std_logic_vector(c_pkt_attr_record_null.egr_port'range);
    
    -- Destination
    o_dest_seg_bus_if       : out seg_bus_if_record_array(g_num_egr_ports-1 downto 0);

    -- Stats
    o_src_pad_event         : out std_logic;
    o_src_drop_event        : out std_logic;
    o_src_drop_cnt          : out std_logic_vector(1 downto 0);
    o_src_drop_2_sops       : out std_logic;
    o_src_drop_2_eops       : out std_logic;
    o_src_drop_congestion   : out std_logic;
    o_src_drop_short        : out std_logic;
    o_src_drop_prev_pad     : out std_logic;

  );
end entity ingress_port_1_0;

architecture rtl of ingress_port_1_0 is
  ---------------------------------------------------
  -- Constants
  ---------------------------------------------------
  constant c_pkt_filt_lat       : natural := 8;
  constant c_seg_bus_width      : natural := i_src_seg_bus_if.data'length * i_src_seg_bus_if.data(0)'length;
  constant c_num_segs           : natural := i_src_seg_bus_if.data'length;
  constant c_num_segs_log       : natural := f_log2_ceil(c_num_segs);
  constant c_seg_width_bits     : natural := i_src_seg_bus_if.data(0)'length;
  constant c_eop_empty_bits     : natural := i_src_seg_bus_if.eop_empty(0)'length;

  ---------------------------------------------------
  -- Signals
  ---------------------------------------------------
  -- Pipelines
  signal meta_valid_pipe           : std_logic_vector(c_pkt_filt_lat-1 downto 0);
  signal meta_fw_meth_pipe         : slv_array(c_pkt_filt_lat-1 downto 0)(c_pkt_attr_record_null.fwd_meth'range);
  signal meta_egr_port_pipe        : slv_array(c_pkt_filt_lat-1 downto 0)(c_pkt_attr_record_null.egr_port'range);

  -- Pkt filter
  signal pkt_filt_seg_bus_if       : seg_bus_if_record;
  signal pkt_filt_abort            : std_logic_vector(c_num_segs-1 downto 0);

  -- Parser
  signal parser_seg_bus_if         : seg_bus_if_record;
  signal parser_pkt_attr_valid     : std_logic;
  signal parser_pkt_attr           : pkt_attr_record;

  -- Classifier
  signal classifier_seg_bus_if     : seg_bus_if_record;
  signal classifier_pkt_attr_valid : std_logic;
  signal classifier_pkt_attr       : pkt_attr_record;
begin

  -- Process Description:
  -- - Delay-matches ing_pkt_filter so that metadata from the ingress port can be
  --   handed off to ing_parser directly
  p_pkt_filter_pipelines : process(i_clk)
    procedure reset is
    begin
      meta_valid_pipe    <= (others=>'0');
      meta_fw_meth_pipe  <= (others=>(others=>'0'));
      meta_egr_port_pipe <= (others=>(others=>'0'));
    end procedure;
  begin
    if(i_clk'event and i_clk='1') then
      if(i_rst='1') then
        reset;
      else
        meta_valid_pipe(c_pkt_filt_lat downto 0) <= meta_valid_pipe(c_pkt_filt_lat-1 downto 0) & i_src_pkt_meta_valid;
        meta_fwd_meth_pipe(c_pkt_filt_lat downto 0) <= meta_fwd_meth_pipe(c_pkt_filt_lat-1 downto 0) & i_src_pkt_meta_fwd_meth;
        meta_egr_port_pipe(c_pkt_filt_lat downto 0) <= meta_egr_port_pipe(c_pkt_filt_lat-1 downto 0) & i_src_pkt_meta_egr_port;
      end if;
    end if;
  end process;

  ing_pkt_filter : entity siriushdl.packet_filter_1_0
    generic map(
      arst0_srst1          => '1',
      rst_act_lvl          => '1',
      seg_bus_width        => c_seg_bus_width,
      num_segs             => c_num_segs,
      max_frame_size_bytes => g_max_frame_size_bytes,
      min_frame_size_bytes => g_min_frame_size_bytes
    )
    port map(
      ----------------------
      -- Source Interface
      ----------------------
      src_clk                  => i_clk,
      src_arst                 => '0',
      src_srst                 => i_rst,

      -- Source Segmented Buses
      src_seg_bus_if           => i_src_seg_bus_if,
      src_pkt_abort            => i_src_pkt_abort,

      -- Source Status
      src_pad_event            => o_src_pad_event,
      src_drop_event           => o_src_drop_event,
      src_drop_cnt             => o_src_drop_cnt,
      src_drop_2_sops          => o_src_drop_2_sops,
      src_drop_2_eops          => o_src_drop_2_eops,
      src_drop_congestion      => o_src_drop_congestion,
      src_drop_short           => o_src_drop_short,
      src_drop_prev_pad        => o_src_drop_prev_pad,

      ----------------------
      -- Filtered Interface
      ----------------------
      -- Destination Segmented Bus
      dest_port_ready          => '1', -- Egress Ports are always ready
      dest_seg_bus_if          => pkt_filt_seg_bus_if,
      dest_pkt_abort           => pkt_filt_abort,
      dest_sop                 => open,
      dest_eop                 => open

    );

  ing_parser : entity siriushdl.ingress_parser_1_0
    generic map(
      g_ing_port_id => g_ing_port_id
    )
    port map(
      i_clk                   => i_clk,
      i_rst                   => i_rst,

      i_src_seg_bus_if        => pkt_filt_seg_bus_if,
      i_src_pkt_abort         => pkt_filt_abort,
      i_src_pkt_meta_valid    => meta_valid_pipe(c_pkt_filt_lat),
      i_src_pkt_meta_fwd_meth => meta_fw_meth_pipe(c_pkt_filt_lat),
      i_src_pkt_meta_egr_port => meta_egr_port_pipe(c_pkt_filt_lat),

      o_dest_seg_bus_if       => parser_seg_bus_if,
      o_dest_pkt_attr_valid   => parser_pkt_attr_valid,
      o_dest_pkt_attr         => parser_pkt_attr

    );

  ing_classifier : ingress_classifier_1_0
    port map(
      i_clk                   => i_clk,
      i_rst                   => i_rst,

      -- Config
      i_ing_port_0_egr_port   => std_logic_vector(to_unsigned(1,i_ing_port_0_egr_port'length)), -- Send anything on Port ID 0 around the ring for now
      i_ing_port_1_egr_port   => std_logic_vector(to_unsigned(0,i_ing_port_0_egr_port'length)), -- Send anything on Port ID 1 (ring port) to the network port for now
      i_ing_port_2_egr_port   => std_logic_vector(to_unsigned(0,i_ing_port_0_egr_port'length)), -- Dont' care; packetizer will use explicit fwd_meth
      i_ing_port_3_egr_port   => std_logic_vector(to_unsigned(0,i_ing_port_0_egr_port'length)), -- Dont' care; packetizer will use explicit fwd_meth

      -- Source
      i_src_seg_bus_if        => parser_seg_bus_if,
      i_src_pkt_attr_valid    => parser_pkt_attr_valid,
      i_src_pkt_attr          => parser_pkt_attr,

      -- Destination
      o_dest_seg_bus_if       => classifier_seg_bus_if,
      o_dest_pkt_attr_valid   => classifier_pkt_attr_valid,
      o_dest_pkt_attr         => classifier_pkt_attr

    );

  -- Process Description:
  -- - Uses the egr_port attribute from classification to fwd the packet to the correct destination on a per-packet basis
  p_egr_select : process(i_clk)
    procedure reset is
    begin
    end procedure;
  begin
    if(i_clk'event and i_clk='1') then
      if(i_rst='1') then
        reset;
      else
      end if;
    end if;
  end process;
end architecture;