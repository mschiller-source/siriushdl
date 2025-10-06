--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- Simple 400G-only Ethernet Parser
-- Does not work for anything other than the specified segmented bus.
-- Could be written more generically in the future to allow for parsing with a different segmented bus.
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
  use siriushdl.pkg_sirius_def.unsigned_array;
  use siriushdl.pkg_sirius_def.slv_array;
  use siriushdl.pkg_sirius_def.slv_array_pipe;
  use siriushdl.pkg_sirius_def.f_slv_array_to_slv;

entity ingress_parser_1_0 is
  generic(
    g_port_id : natural
  );
  port(
    i_clk                   : in  std_logic;
    i_rst                   : in  std_logic;
    
    i_src_seg_bus_if        : in  seg_bus_if_record(
                                    data(15 downto 0)(63 downto 0),
                                    inframe(15 downto 0),
                                    eop_empty(15 downto 0)(2 downto 0)
                                  );
    i_src_pkt_abort         : in  std_logic_vector(15 downto 0);
    i_src_pkt_meta_valid    : in  std_logic;
    i_src_pkt_meta_stream_id: in  unsigned(c_pkt_attr_record_null.stream_id'range);
    
    o_dest_seg_bus_if       : out seg_bus_if_record(
                                    data(15 downto 0)(63 downto 0),
                                    inframe(15 downto 0),
                                    eop_empty(15 downto 0)(2 downto 0)
                                  );
    o_dest_pkt_abort        : out std_logic_vector(15 downto 0);
    o_dest_pkt_attr_valid   : out std_logic;
    o_dest_pkt_attr         : out pkt_attr_record

  );
end entity ingress_parser_1_0;

architecture rtl of ingress_parser_1_0 is
  ---------------------------------------------------
  -- Constants
  ---------------------------------------------------
  constant c_parser_lat                   : natural := 4;
  constant c_seg_bus_width                : natural := i_src_seg_bus_if.data'length * i_src_seg_bus_if.data(0)'length;
  constant c_num_segs                     : natural := i_src_seg_bus_if.data'length;
  constant c_num_segs_log                 : natural := f_log2_ceil(c_num_segs);
  constant c_seg_width_bits               : natural := i_src_seg_bus_if.data(0)'length;
  constant c_eop_empty_bits               : natural := i_src_seg_bus_if.eop_empty(0)'length;

  ---------------------------------------------------
  -- Signals
  ---------------------------------------------------
  signal src_seg_bus_if_ctrl              : seg_bus_if_ctrl_record(
                                             inframe(c_num_segs-1 downto 0),
                                             eop_empty(c_num_segs-1 downto 0)(c_eop_empty_bits-1 downto 0)
                                            );

  -- Stage 0
  signal meta_valid_pipe                  : std_logic_vector(c_parser_lat downto 0);
  signal meta_stream_id_pipe              : unsigned_array(c_parser_lat downto 0)(c_pkt_attr_record_null.stream_id'range);
  signal src_seg_bus_if_data_pipe         : slv_array_pipe(c_parser_lat downto 1)(c_num_segs-1 downto 0)(c_seg_width_bits-1 downto 0);
  signal src_seg_bus_if_ctrl_pipe         : seg_bus_if_ctrl_record_array(c_parser_lat downto 1)(
                                             inframe(c_num_segs-1 downto 0),
                                             eop_empty(c_num_segs-1 downto 0)(c_eop_empty_bits-1 downto 0)
                                            );
  signal last_valid_inframe               : std_logic_vector(c_num_segs-1 downto 0);
  signal src_seg_bus_sop_pipe             : slv_array(c_parser_lat downto 1)(c_num_segs-1 downto 0);
  signal sop_word_map                          : std_logic_vector(c_num_segs-1 downto 0);
  signal sop_word_map_d                        : std_logic_vector(c_num_segs-1 downto 0);
  signal src_seg_bus_eop_pipe             : slv_array(c_parser_lat downto 1)(c_num_segs-1 downto 0);
  signal src_seg_bus_sop_any_pipe         : std_logic_vector(c_parser_lat downto 1);
  signal src_seg_bus_eop_any_pipe         : std_logic_vector(c_parser_lat downto 1);
  signal any_abort_pipe                   : std_logic_vector(c_parser_lat downto 1);
  signal src_pkt_abort_pipe               : slv_array(c_parser_lat downto 1)(c_num_segs-1 downto 0);
  signal sop_index                        : unsigned(c_num_segs_log-1 downto 0);

  -- Stage 1
  signal shift_index                      : unsigned_array(c_num_segs-1 downto 0)(c_num_segs_log-1 downto 0);

  -- Stage 2
  signal sop_word                         : slv_array(c_num_segs-1 downto 0)(c_seg_width_bits-1 downto 0);

  -- Others
  signal sop_word_slv                     : std_logic_vector(c_seg_bus_width-1 downto 0);
begin

  -- Split out control vs. data to reduce reset routing
  src_seg_bus_if_ctrl.valid     <= i_src_seg_bus_if.valid;
  src_seg_bus_if_ctrl.inframe   <= i_src_seg_bus_if.inframe;
  src_seg_bus_if_ctrl.eop_empty <= i_src_seg_bus_if.eop_empty;

  -- Process Description:
  --  - Normalizes segmented bus into 1 word that is 
  p_parse : process(i_clk)
    procedure reset is
    begin
      -- Stage 0
      for stage in 1 to c_parser_lat loop
        src_seg_bus_if_ctrl_pipe(stage).valid     <= '0';
        src_seg_bus_if_ctrl_pipe(stage).inframe   <= (others=>'0');
        src_seg_bus_if_ctrl_pipe(stage).eop_empty <= (others=>(others=>'0'));
      end loop;
      meta_valid_pipe                 <= (others=>'0');
      meta_stream_id_pipe             <= (others=>(others=>'0'));
      any_abort_pipe                  <= (others=>'0');
      src_pkt_abort_pipe              <= (others=>(others=>'0'));
      sop_index                       <= to_unsigned(0,sop_index'length);
      last_valid_inframe              <= (others=>'0');
      src_seg_bus_sop_pipe            <= (others=>(others=>'0'));
      src_seg_bus_eop_pipe            <= (others=>(others=>'0'));
      src_seg_bus_sop_any_pipe        <= (others=>'0');
      src_seg_bus_eop_any_pipe        <= (others=>'0');
      -- Stage 1
      shift_index                     <= (others=>(others=>'0'));
      sop_word_map                    <= (others=>'0');
      sop_word_map_d                  <= (others=>'0');
      -- Stage 2
      sop_word                        <= (others=>(others=>'0'));
      -- Stage 3
      o_dest_pkt_abort                <= (others=>'0');
      o_dest_pkt_attr_valid           <= '0';
      o_dest_pkt_attr                 <= c_pkt_attr_record_null;
    end procedure;
  begin
    if(i_clk'event and i_clk='1') then
      if(i_rst='1') then
        reset;
      else
        ------------------------------
        -- Pipelines
        ------------------------------
        meta_valid_pipe(c_parser_lat downto 1) <= meta_valid_pipe(c_parser_lat-1 downto 1) & i_src_pkt_meta_valid;
        meta_stream_id_pipe(c_parser_lat downto 1) <= meta_stream_id_pipe(c_parser_lat-1 downto 1) & i_src_pkt_meta_stream_id;
        src_seg_bus_if_ctrl_pipe(c_parser_lat downto 1) <= src_seg_bus_if_ctrl_pipe(c_parser_lat-1 downto 1) & src_seg_bus_if_ctrl; -- DEFAULT (overriden in in Stage 3)
        -- Assigned in Stage 0
        src_seg_bus_sop_pipe(c_parser_lat downto 2) <= src_seg_bus_sop_pipe(c_parser_lat-1 downto 1);
        src_seg_bus_eop_pipe(c_parser_lat downto 2) <= src_seg_bus_eop_pipe(c_parser_lat-1 downto 1);
        src_seg_bus_sop_any_pipe(c_parser_lat downto 2) <= src_seg_bus_sop_any_pipe(c_parser_lat-1 downto 1);
        src_seg_bus_eop_any_pipe(c_parser_lat downto 2) <= src_seg_bus_eop_any_pipe(c_parser_lat-1 downto 1);
        any_abort_pipe(c_parser_lat downto 2) <= any_abort_pipe(c_parser_lat-1 downto 1);
        src_pkt_abort_pipe(c_parser_lat downto 2) <= src_pkt_abort_pipe(c_parser_lat-1 downto 1);

        ------------------------------
        -- Stage 0
        ------------------------------
        -- Generate SOP/EOP locations for the segments
        src_seg_bus_sop_pipe(1)     <= (others=>'0'); -- DEFAULT
        src_seg_bus_sop_any_pipe(1) <= '0'; -- DEFAULT
        src_seg_bus_eop_pipe(1)     <= (others=>'0'); -- DEFAULT
        src_seg_bus_eop_any_pipe(1) <= '0'; -- DEFAULT
        any_abort_pipe(1)           <= '0'; -- DEFAULT
        src_pkt_abort_pipe(1)       <= (others=>'0'); -- DEFAULT
        sop_index                   <= to_unsigned(0,sop_index'length); -- DEFAULT
        if(i_src_seg_bus_if.valid='1') then
          last_valid_inframe <= i_src_seg_bus_if.inframe;
          for seg in 0 to c_num_segs-1 loop
            if(seg=c_num_segs-1) then
              -- If looking at most significant segment, need to check the last segment of the previous cycle to infer SOP/EOP
              -- SOP segments
              if(i_src_seg_bus_if.inframe(seg)='1' and last_valid_inframe(0)='0') then
                sop_index <= to_unsigned(seg,sop_index'length);
                src_seg_bus_sop_pipe(1)(seg) <= '1';
                src_seg_bus_sop_any_pipe(1)  <= '1';
              end if;
              -- EOP segments
              if(i_src_seg_bus_if.inframe(seg)='0' and last_valid_inframe(0)='1') then
                src_seg_bus_eop_pipe(1)(seg) <= '1';
                src_seg_bus_eop_any_pipe(1)  <= '1';
              end if;
            else
              -- SOP segments
              if(i_src_seg_bus_if.inframe(seg)='1' and i_src_seg_bus_if.inframe(seg+1)='0') then
                sop_index <= to_unsigned(seg,sop_index'length);
                src_seg_bus_sop_pipe(1)(seg) <= '1';
                src_seg_bus_sop_any_pipe(1)  <= '1';
              end if;
              -- EOP segments
              if(i_src_seg_bus_if.inframe(seg)='0' and i_src_seg_bus_if.inframe(seg+1)='1') then
                src_seg_bus_eop_pipe(1)(seg) <= '1';
                src_seg_bus_eop_any_pipe(1)  <= '1';
              end if;
            end if;

            if(i_src_pkt_abort(seg)='1') then -- Client aborted the packet
              any_abort_pipe(1) <= '1';
              src_pkt_abort_pipe(1)(seg) <= '1';
            end if;
          end loop;
        end if;

        ------------------------------
        -- Stage 1
        ------------------------------
        sop_word_map   <= (others=>'0'); -- DEFAULT
        sop_word_map_d <= (others=>'0'); -- DEFAULT
        if(src_seg_bus_if_ctrl_pipe(1).valid='1' and src_seg_bus_sop_any_pipe(1)='1') then
          for seg in c_num_segs-1 downto 0 loop
            -- For each "destination" segment of the segmented bus, generate source segments indices.
            -- The contents of shift_index(seg) refers to which segment of ingress data needs to be applied to the real output bus.
            -- Need to align first word of the bus to simplify parsing.
            -- For example if the SOP happened on segment 13 shift_index(15)=13, which later instructs the pipeline to
            -- assign sop_word_data(15) <= src_seg_bus_if_data_pipe(*)(13);
            shift_index(seg) <= seg - (c_num_segs-1-sop_index);
            if(src_seg_bus_sop_pipe(1)(seg)='1') then
              if(seg=c_num_segs-1) then
                sop_word_map   <= (others=>'1');
                sop_word_map_d <= (others=>'0');
              else
                sop_word_map(c_num_segs-1 downto (c_num_segs-1-seg)) <= (others=>'1');
                sop_word_map_d((c_num_segs-1-seg)-1 downto 0) <= (others=>'1');
              end if;
            end if;
          end loop;
        end if;

        ------------------------------
        -- Stage 2
        ------------------------------
        sop_word <= (others=>(others=>'0')); -- DEFAULT
        if(src_seg_bus_if_ctrl_pipe(2).valid='1') then
          for dest_seg in c_num_segs-1 downto 0 loop
            if(sop_word_map(dest_seg)='1') then
              for src_seg in c_num_segs-1 downto 0 loop
                if(shift_index(dest_seg)=src_seg) then
                  sop_word(dest_seg) <= src_seg_bus_if_data_pipe(2)(src_seg);
                end if;
              end loop;
            elsif(sop_word_map_d(dest_seg)='1') then
              for src_seg in c_num_segs-1 downto 0 loop
                if(shift_index(dest_seg)=src_seg) then
                  sop_word(dest_seg) <= src_seg_bus_if_data_pipe(1)(src_seg); -- Look ahead to get remainder of data for sop_word
                end if;
              end loop;
            end if;
          end loop;
        end if;

        ------------------------------
        -- Stage 3
        ------------------------------
        o_dest_pkt_abort <= src_pkt_abort_pipe(3);
        o_dest_pkt_attr <= c_pkt_attr_record_null;
        o_dest_pkt_attr_valid <= '0';
        if(src_seg_bus_if_ctrl_pipe(3).valid='1' and src_seg_bus_sop_any_pipe(3)='1') then
          o_dest_pkt_attr_valid <= '1';

          -- Ingress
          o_dest_pkt_attr.ing_port <= to_unsigned(g_port_id,o_dest_pkt_attr.ing_port'length);

          -- MAC Addrs
          o_dest_pkt_attr.mac_da   <= sop_word_slv(c_400g_eth_offset_mac_da_start downto c_400g_eth_offset_mac_da_end);
          o_dest_pkt_attr.mac_sa   <= sop_word_slv(c_400g_eth_offset_mac_sa_start downto c_400g_eth_offset_mac_sa_end);

          -- VLAN Tag stack + ethertype
          if(sop_word_slv(c_400g_eth_offset_vlan1_tpid_start downto c_400g_eth_offset_vlan1_tpid_end)=c_ethertype_vlan_dtpid or
             sop_word_slv(c_400g_eth_offset_vlan1_tpid_start downto c_400g_eth_offset_vlan1_tpid_end)=c_ethertype_vlan_stpid or
             sop_word_slv(c_400g_eth_offset_vlan1_tpid_start downto c_400g_eth_offset_vlan1_tpid_end)=c_ethertype_vlan_qtpid) then
            -- At least one VLAN tag
            o_dest_pkt_attr.vlan1_tpid  <= sop_word_slv(c_400g_eth_offset_vlan1_tpid_start downto c_400g_eth_offset_vlan1_tpid_end);
            o_dest_pkt_attr.vlan1_pbits <= sop_word_slv(c_400g_eth_offset_vlan1_pbit_start downto c_400g_eth_offset_vlan1_pbit_end);
            o_dest_pkt_attr.vlan1_dei   <= sop_word_slv(c_400g_eth_offset_vlan1_dei_end);
            o_dest_pkt_attr.vlan1_vid   <= sop_word_slv(c_400g_eth_offset_vlan1_vid_start downto c_400g_eth_offset_vlan1_vid_end);

            -- Check for other VLANs
            if(sop_word_slv(c_400g_eth_offset_vlan1_tpid_start-32 downto c_400g_eth_offset_vlan1_tpid_end-32)=c_ethertype_vlan_dtpid or
               sop_word_slv(c_400g_eth_offset_vlan1_tpid_start-32 downto c_400g_eth_offset_vlan1_tpid_end-32)=c_ethertype_vlan_stpid or
               sop_word_slv(c_400g_eth_offset_vlan1_tpid_start-32 downto c_400g_eth_offset_vlan1_tpid_end-32)=c_ethertype_vlan_qtpid) then
              -- Two VLAN tags - stop counting
              o_dest_pkt_attr.vlan_tag_cnt <= to_unsigned(2,o_dest_pkt_attr.vlan_tag_cnt'length);
              o_dest_pkt_attr.vlan2_tpid   <= sop_word_slv(c_400g_eth_offset_vlan1_tpid_start-32 downto c_400g_eth_offset_vlan1_tpid_end-32);
              o_dest_pkt_attr.vlan2_pbits  <= sop_word_slv(c_400g_eth_offset_vlan1_pbit_start-32 downto c_400g_eth_offset_vlan1_pbit_end-32);
              o_dest_pkt_attr.vlan2_dei    <= sop_word_slv(c_400g_eth_offset_vlan1_dei_end-32);
              o_dest_pkt_attr.vlan2_vid    <= sop_word_slv(c_400g_eth_offset_vlan1_vid_start-32 downto c_400g_eth_offset_vlan1_vid_end-32);
              o_dest_pkt_attr.ethertype        <= sop_word_slv(c_400g_eth_offset_0_vlan_etype_start-64 downto c_400g_eth_offset_0_vlan_etype_end-64);
            else
              -- One VLAN tag only
              o_dest_pkt_attr.vlan_tag_cnt <= to_unsigned(1,o_dest_pkt_attr.vlan_tag_cnt'length);
              o_dest_pkt_attr.ethertype <= sop_word_slv(c_400g_eth_offset_0_vlan_etype_start-32 downto c_400g_eth_offset_0_vlan_etype_end-32);
            end if;
          else
            -- No VLAN tags
            o_dest_pkt_attr.ethertype <= sop_word_slv(c_400g_eth_offset_0_vlan_etype_start downto c_400g_eth_offset_0_vlan_etype_end);
          end if;

          -- Egress
          o_dest_pkt_attr.stream_id <= meta_stream_id_pipe(3);
        end if;

      end if;
    end if;
  end process;

  sop_word_slv <= f_slv_array_to_slv(sop_word);

  -- No resets on these pipelines to minimize reset routing
  -- Data is only used when qualified by a control signal that is reset
  p_data_pipe : process(i_clk)
  begin
    if(i_clk'event and i_clk='1') then
      ------------------------------
      -- Pipelines
      ------------------------------
      src_seg_bus_if_data_pipe(c_parser_lat downto 2) <= src_seg_bus_if_data_pipe(c_parser_lat-1 downto 1);
      src_seg_bus_if_data_pipe(1)                     <= i_src_seg_bus_if.data;
    end if;
  end process;

  -- Assign outputs from the end of the pipeline
  o_dest_seg_bus_if.valid     <= src_seg_bus_if_ctrl_pipe(c_parser_lat).valid;
  o_dest_seg_bus_if.inframe   <= src_seg_bus_if_ctrl_pipe(c_parser_lat).inframe;
  o_dest_seg_bus_if.eop_empty <= src_seg_bus_if_ctrl_pipe(c_parser_lat).eop_empty;
  o_dest_seg_bus_if.data      <= src_seg_bus_if_data_pipe(c_parser_lat);
end architecture;