--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- Uses packet attributes to feed a match->action engine for controlling flow of data
--------------------------------------------------------------------------------
-- Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

library siriushdl;
  use siriushdl.seg_bus_package_common.all;
  use siriushdl.pkg_sirius_def.f_log2_ceil;
  use siriushdl.pkg_sirius_def.slv_array;
  use siriushdl.pkg_sirius_def.slv_array_pipe;
  use siriushdl.lu_config_cheby_1_0_consts_pkg.all;

entity ingress_classifier_1_0 is
  generic(
    g_port_id               : natural;
    g_num_egr_ports         : natural;
    g_allow_hairpin         : std_logic;
    g_allow_egr             : std_logic_vector;
    g_num_streams_log       : natural
  );
  port(
    i_clk                   : in  std_logic;
    i_rst                   : in  std_logic;

    -- Config
    i_lu_mode               : in  unsigned(1 downto 0);

    -- Source
    i_src_seg_bus_if        : in  seg_bus_if_record;
    i_src_pkt_abort         : in  std_logic_vector(15 downto 0);
    i_src_pkt_attr_valid    : in  std_logic;
    i_src_pkt_attr          : in  pkt_attr_record;
   
    -- LU Table
    o_lu_search             : out std_logic;
    o_lu_search_data        : out std_logic_vector(g_num_streams_log-1 downto 0);
    i_lu_result             : in  std_logic;
    i_lu_result_data        : in  std_logic_vector(31 downto 0);
    
    -- Destination
    o_dest_seg_bus_if       : out seg_bus_if_record;
    o_dest_pkt_abort        : out std_logic_vector(15 downto 0);
    o_dest_pkt_attr_valid   : out std_logic;
    o_dest_pkt_attr         : out pkt_attr_record

  );
end entity ingress_classifier_1_0;

architecture rtl of ingress_classifier_1_0 is
  ---------------------------------------------------
  -- Constants
  ---------------------------------------------------
  constant c_classifier_lat     : natural := 5;
  constant c_seg_bus_width      : natural := i_src_seg_bus_if.data'length * i_src_seg_bus_if.data(0)'length; -- @suppress "Unused declaration"
  constant c_num_segs           : natural := i_src_seg_bus_if.data'length;
  constant c_num_segs_log       : natural := f_log2_ceil(c_num_segs); -- @suppress "Unused declaration"
  constant c_seg_width_bits     : natural := i_src_seg_bus_if.data(0)'length;
  constant c_eop_empty_bits     : natural := i_src_seg_bus_if.eop_empty(0)'length;
  constant c_lu_mode_ing_port   : unsigned(1 downto 0) := to_unsigned(0, 2);
  constant c_lu_mode_stream_id  : unsigned(1 downto 0) := to_unsigned(1, 2);

  ---------------------------------------------------
  -- Signals
  ---------------------------------------------------
  signal src_seg_bus_if_ctrl      : seg_bus_if_ctrl_record(
                                     inframe(c_num_segs-1 downto 0),
                                     eop_empty(c_num_segs-1 downto 0)(c_eop_empty_bits-1 downto 0)
                                    );
  signal src_seg_bus_if_ctrl_pipe : seg_bus_if_ctrl_record_array(c_classifier_lat-1 downto 0)(
                                     inframe(c_num_segs-1 downto 0),
                                     eop_empty(c_num_segs-1 downto 0)(c_eop_empty_bits-1 downto 0)
                                    );
  signal src_pkt_abort_pipe       : slv_array(c_classifier_lat-1 downto 0)(i_src_pkt_abort'range);
  signal src_seg_bus_if_data_pipe : slv_array_pipe(c_classifier_lat-1 downto 0)(c_num_segs-1 downto 0)(c_seg_width_bits-1 downto 0);
  signal src_pkt_attr_pipe        : pkt_attr_record_array(c_classifier_lat-1 downto 0);
  signal lu_tbl_result_valid      : std_logic;
  signal lu_tbl_result_egr_port   : unsigned(c_pkt_attr_record_null.egr_port'range);
  signal lu_tbl_result_bcast      : std_logic;
  signal lu_tbl_result_snoop      : std_logic;
begin

  src_seg_bus_if_ctrl.valid     <= i_src_seg_bus_if.valid;
  src_seg_bus_if_ctrl.inframe   <= i_src_seg_bus_if.inframe;
  src_seg_bus_if_ctrl.eop_empty <= i_src_seg_bus_if.eop_empty;

  lu_tbl_result_valid      <= i_lu_result_data(c_LU_CONFIG_LU_TBL_ENTRIES_0_LU_VALID_OFFSET);
  lu_tbl_result_egr_port   <= unsigned(i_lu_result_data(c_LU_CONFIG_LU_TBL_ENTRIES_0_LU_EGR_PORT_OFFSET+c_LU_CONFIG_LU_TBL_ENTRIES_0_LU_EGR_PORT_WIDTH-1 downto c_LU_CONFIG_LU_TBL_ENTRIES_0_LU_EGR_PORT_OFFSET));
  lu_tbl_result_bcast      <= i_lu_result_data(c_LU_CONFIG_LU_TBL_ENTRIES_0_LU_BROADCAST_OFFSET);
  lu_tbl_result_snoop      <= i_lu_result_data(c_LU_CONFIG_LU_TBL_ENTRIES_0_LU_SNOOP_OFFSET);

  -- Process Description:
  --  - Uses packet attributes to feed a match->action engine for controlling flow of data
  p_classify : process(i_clk)
    procedure reset is
    begin
      o_lu_search           <= '0';
      o_lu_search_data      <= (others=>'0');
      src_pkt_abort_pipe    <= (others=>(others=>'0'));
      o_dest_pkt_attr_valid <= '0';
      o_dest_pkt_attr       <= c_pkt_attr_record_null;
      for stage in c_classifier_lat-1 downto 0 loop
        src_seg_bus_if_ctrl_pipe(stage).valid     <= '0';
        src_seg_bus_if_ctrl_pipe(stage).inframe   <= (others=>'0');
        src_seg_bus_if_ctrl_pipe(stage).eop_empty <= (others=>(others=>'0'));
      end loop;
    end procedure;
  begin
    if(i_clk'event and i_clk='1') then
      if(i_rst='1') then
        reset;
      else
        -- Split out control vs. data to reduce reset routing
        src_seg_bus_if_ctrl_pipe <= src_seg_bus_if_ctrl_pipe(c_classifier_lat-2 downto 0) & src_seg_bus_if_ctrl;
        src_pkt_abort_pipe <= src_pkt_abort_pipe(c_classifier_lat-2 downto 0) & i_src_pkt_abort;

        o_lu_search      <= '0'; -- DEFAULT
        o_lu_search_data <= (others=>'0'); -- DEFAULT
        if(i_src_seg_bus_if.valid='1' and i_src_pkt_attr_valid='1') then
          o_lu_search <= '1';
          if(i_lu_mode=c_lu_mode_ing_port) then
            o_lu_search_data <= std_logic_vector(resize(i_src_pkt_attr.ing_port,g_num_streams_log));
          elsif(i_lu_mode=c_lu_mode_stream_id) then
            o_lu_search_data <= std_logic_vector(resize(i_src_pkt_attr.stream_id,g_num_streams_log));
          end if;
        end if;

        o_dest_pkt_attr_valid <= '0'; -- DEFAULT
        o_dest_pkt_attr <= src_pkt_attr_pipe(c_classifier_lat-2); -- DEFAULT
        if(i_lu_result='1') then
          if(lu_tbl_result_valid='1') then
            if(g_allow_hairpin='1') then
              -- Hairpin allowed
              -- Now check if the egress port actually exists
              for egr_port in g_num_egr_ports-1 downto 0 loop
                if(unsigned(lu_tbl_result_egr_port)=to_unsigned(egr_port,lu_tbl_result_egr_port'length)) then
                  if(g_allow_egr(egr_port)='1') then
                    -- Egress port exists
                    o_dest_pkt_attr_valid <= '1';
                  end if;
                end if;
              end loop;
            else
              -- Hairpinning not allowed
              -- Now check if the egress port actually exists
              for egr_port in g_num_egr_ports-1 downto 0 loop
                if(unsigned(lu_tbl_result_egr_port)=to_unsigned(egr_port,lu_tbl_result_egr_port'length) and
                   unsigned(lu_tbl_result_egr_port)/=to_unsigned(g_port_id,lu_tbl_result_egr_port'length)) then
                  if(g_allow_egr(egr_port)='1') then
                    -- Egress port exists and not a hairpin
                    o_dest_pkt_attr_valid <= '1';
                  end if;
                end if;
              end loop;
            end if;

            o_dest_pkt_attr.egr_port <= lu_tbl_result_egr_port;
            o_dest_pkt_attr.bcast    <= lu_tbl_result_bcast;
            o_dest_pkt_attr.snoop    <= lu_tbl_result_snoop;
          end if;
        end if;
      end if;
    end if;
  end process;

  -- No resets on these pipelines to minimize reset routing
  -- Data is only used when qualified by a control signal that is reset
  p_data_pipe : process(i_clk)
  begin
    if(i_clk'event and i_clk='1') then
      ------------------------------
      -- Pipelines
      ------------------------------
      src_seg_bus_if_data_pipe(c_classifier_lat-1 downto 1) <= src_seg_bus_if_data_pipe(c_classifier_lat-2 downto 0);
      src_seg_bus_if_data_pipe(0)                           <= i_src_seg_bus_if.data; -- DEFAULT
      src_pkt_attr_pipe(c_classifier_lat-1 downto 1) <= src_pkt_attr_pipe(c_classifier_lat-2 downto 0);
      src_pkt_attr_pipe(0)                           <= i_src_pkt_attr; -- DEFAULT
    end if;
  end process;

  -- Assign outputs from the end of the pipeline
  o_dest_seg_bus_if.valid     <= src_seg_bus_if_ctrl_pipe(c_classifier_lat-1).valid;
  o_dest_seg_bus_if.inframe   <= src_seg_bus_if_ctrl_pipe(c_classifier_lat-1).inframe;
  o_dest_seg_bus_if.eop_empty <= src_seg_bus_if_ctrl_pipe(c_classifier_lat-1).eop_empty;
  o_dest_seg_bus_if.data      <= src_seg_bus_if_data_pipe(c_classifier_lat-1);
  o_dest_pkt_abort            <= src_pkt_abort_pipe(c_classifier_lat-1);

end architecture;