--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- Uses the classified attributes (egress port, broadcast, snoop) to demultiplex
-- the ingressing seg bus to an egress port.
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
  use siriushdl.pkg_sirius_def.unsigned_array;

entity ingress_output_selector_1_0 is
  generic(
    g_num_egr_ports : natural
  );
  port(
    i_clk                   : in  std_logic;
    i_rst                   : in  std_logic;

    -- Source
    i_src_seg_bus_if        : in  seg_bus_if_record;
    i_src_pkt_abort         : in  std_logic_vector(15 downto 0);
    i_src_pkt_attr_valid    : in  std_logic;
    i_src_pkt_attr          : in  pkt_attr_record;
    
    -- Destination
    o_dest_seg_bus_if       : out seg_bus_if_record_array(g_num_egr_ports-1 downto 0);
    o_dest_pkt_abort        : out slv_array(g_num_egr_ports-1 downto 0)(15 downto 0);
    o_dest_pkt_attr_valid   : out std_logic_vector(g_num_egr_ports-1 downto 0);
    o_dest_pkt_attr         : out pkt_attr_record_array(g_num_egr_ports-1 downto 0);

    -- Status
    o_drop                  : out std_logic

  );
end entity ingress_output_selector_1_0;

architecture rtl of ingress_output_selector_1_0 is
  ---------------------------------------------------
  -- Types
  ---------------------------------------------------
  type t_output_state is (
    idle,
    in_pkt
  );
  
  ---------------------------------------------------
  -- Constants
  ---------------------------------------------------
  constant c_seg_bus_width      : natural := i_src_seg_bus_if.data'length * i_src_seg_bus_if.data(0)'length; -- @suppress "Unused declaration"
  constant c_num_segs           : natural := i_src_seg_bus_if.data'length;
  constant c_num_segs_log       : natural := f_log2_ceil(c_num_segs);
  constant c_seg_width_bits     : natural := i_src_seg_bus_if.data(0)'length;
  constant c_eop_empty_bits     : natural := i_src_seg_bus_if.eop_empty(0)'length;
  constant c_num_egr_ports_log  : natural := f_log2_ceil(g_num_egr_ports);

  ---------------------------------------------------
  -- Signals
  ---------------------------------------------------
  signal src_seg_bus_if_ctrl    : seg_bus_if_ctrl_record(
                                             inframe(c_num_segs-1 downto 0),
                                             eop_empty(c_num_segs-1 downto 0)(c_eop_empty_bits-1 downto 0)
                                            );
  signal src_pkt_abort_reg      : std_logic_vector(i_src_pkt_abort'range);
  signal last_valid_inframe     : std_logic_vector(c_num_segs-1 downto 0);
  signal src_seg_bus_if_data    : slv_array(c_num_segs-1 downto 0)(c_seg_width_bits-1 downto 0);
  signal src_pkt_attr_valid_reg : std_logic;
  signal src_pkt_attr_reg       : pkt_attr_record;
  signal output_state           : t_output_state;
  signal output_map             : unsigned_array(g_num_egr_ports-1 downto 0)(c_num_segs-1 downto 0);
  signal egr_port_select        : unsigned(c_num_egr_ports_log-1 downto 0);
  signal sop                    : std_logic_vector(g_num_egr_ports-1 downto 0);
begin


  -- Process Description:
  -- - Uses the egr_port attribute from classification to fwd the packet to the correct destination on a per-packet basis
  p_output_select : process(i_clk)
    procedure reset is
    begin
      src_seg_bus_if_ctrl.valid     <= '0';
      src_seg_bus_if_ctrl.inframe   <= (others=>'0');
      src_seg_bus_if_ctrl.eop_empty <= (others=>(others=>'0'));
      src_pkt_abort_reg             <= (others=>'0');
      src_pkt_attr_valid_reg        <= '0';
      src_pkt_attr_reg              <= c_pkt_attr_record_null;
      last_valid_inframe            <= (others=>'0');
      output_state                  <= idle;
      egr_port_select               <= (others=>'0');
      sop                           <= (others=>'0');
      o_drop                        <= '0';
      o_dest_pkt_abort              <= (others=>(others=>'0'));
      for egr_port in g_num_egr_ports-1 downto 0 loop
        output_map(egr_port)                  <= (others=>'0');
        o_dest_seg_bus_if(egr_port).valid     <= '0';
        o_dest_seg_bus_if(egr_port).inframe   <= (c_num_segs-1 downto 0=>'0');
        o_dest_seg_bus_if(egr_port).data      <= (c_num_segs-1 downto 0=>(c_seg_width_bits-1 downto 0=>'0'));
        o_dest_seg_bus_if(egr_port).eop_empty <= (c_num_segs-1 downto 0=>(c_eop_empty_bits-1 downto 0=>'0'));
        o_dest_pkt_attr_valid(egr_port)       <= '0';
        o_dest_pkt_attr(egr_port)             <= c_pkt_attr_record_null;
      end loop;
    end procedure;
    variable v_sop       : boolean;
    variable v_sop_index : unsigned (c_num_segs_log-1 downto 0);
    variable v_eop       : boolean;
    variable v_eop_index : unsigned (c_num_segs_log-1 downto 0);
  begin
    if(i_clk'event and i_clk='1') then
      if(i_rst='1') then
        reset;
      else
        -- Split out control vs. data to reduce reset routing
        src_seg_bus_if_ctrl.valid     <= i_src_seg_bus_if.valid;
        src_seg_bus_if_ctrl.inframe   <= i_src_seg_bus_if.inframe;
        src_seg_bus_if_ctrl.eop_empty <= i_src_seg_bus_if.eop_empty;
        src_pkt_attr_valid_reg        <= i_src_pkt_attr_valid;
        src_pkt_attr_reg              <= i_src_pkt_attr;

        src_pkt_abort_reg <= i_src_pkt_abort;

        if(i_src_seg_bus_if.valid='1') then
          last_valid_inframe <= i_src_seg_bus_if.inframe;
        end if;

        -- SOP/EOP logic reused by the states
        v_sop       := false; -- DEFAULT
        v_sop_index := to_unsigned(c_num_segs_log-1, v_eop_index'length); -- DEFAULT
        v_eop       := false; -- DEFAULT
        v_eop_index := to_unsigned(c_num_segs_log-1, v_eop_index'length); -- DEFAULT
        for seg in c_num_segs-1 downto 0 loop
          -- SOP
          if(seg=c_num_segs-1) then
            -- If looking at most significant segment, need to check the last segment of the previous cycle to infer SOP/EOP
            if(i_src_seg_bus_if.inframe(seg)='1' and last_valid_inframe(0)='0') then
              v_sop := true;
              v_sop_index := to_unsigned(seg,v_eop_index'length);
            end if;
          else
            if(i_src_seg_bus_if.inframe(seg)='1' and i_src_seg_bus_if.inframe(seg+1)='0') then
              v_sop := true;
              v_sop_index := to_unsigned(seg,v_sop_index'length);
            end if;
          end if;

          -- EOP
          if(seg=c_num_segs-1) then
            -- If looking at most significant segment, need to check the last segment of the previous cycle to infer SOP/EOP
            if(i_src_seg_bus_if.inframe(seg)='0' and last_valid_inframe(0)='1') then
              v_eop := true;
              v_eop_index := to_unsigned(seg,v_eop_index'length);
            end if;
          else
            if(i_src_seg_bus_if.inframe(seg)='0' and i_src_seg_bus_if.inframe(seg+1)='1') then
              v_eop := true;
              v_eop_index := to_unsigned(seg,v_eop_index'length);
            end if;
          end if;
        end loop;

        case(output_state) is
          when idle =>
            -- Check for pkt_attr_valid='1' too since a dropped packet won't have pkt_attr_valid='1'
            output_map <= (others=>(others=>'0')); -- DEFAULT
            sop <= (others=>'0'); -- DEFAULT
            o_drop <= '0'; -- DEFAULT
            if(i_src_seg_bus_if.valid='1') then
              -- Only leave idle if there was also a pkt_attr_valid='1'
              if(i_src_pkt_attr_valid='1') then
                output_state <= in_pkt;

                -- Find which segment has the SOP and enable all words of the lane until you find the EOP
                for seg in c_num_segs-1 downto 0 loop
                  if(v_sop) then
                    -- Manage start of new packet
                    for sop_port in g_num_egr_ports-1 downto 0 loop
                      if(sop_port = i_src_pkt_attr.egr_port) then
                        sop(sop_port) <= '1';
                        egr_port_select <= to_unsigned(sop_port,egr_port_select'length);
                        for seg in c_num_segs-1 downto 0 loop
                          if(v_sop_index = to_unsigned(seg,v_eop_index'length)) then
                            output_map(sop_port)(seg downto 0) <= (others=>'1');
                          end if;
                        end loop;
                      end if;
                    end loop;
                  end if;
                end loop;
              else
                -- Can have valid in idle without pkt_attr_valid (dropping packet)
                -- v_sop=true without pkt_attr_valid --> increment drop count
                if(v_sop) then
                  o_drop <= '1';
                end if;
              end if;
            end if;

          when in_pkt =>
            output_map <= (others=>(others=>'0')); -- DEFAULT
            sop        <= (others=>'0');

            if(i_src_seg_bus_if.valid='1') then
              if(v_eop) then
                -- Manage end of current packet
                for eop_port in g_num_egr_ports-1 downto 0 loop
                  if(eop_port = egr_port_select) then
                    for seg in c_num_segs-1 downto 0 loop
                      if(v_eop_index = to_unsigned(seg,v_eop_index'length)) then
                        output_map(eop_port)(c_num_segs-1 downto seg) <= (others=>'1');
                      end if;
                    end loop;
                  end if;
                end loop;
                
                -- Only go back to in_pkt if there was also a pkt_attr_valid='1'
                if(i_src_pkt_attr_valid='1') then
                  output_state <= in_pkt;

                  -- Find which segment has the SOP and enable all words of the lane until you find the EOP
                  for seg in c_num_segs-1 downto 0 loop
                    if(v_sop) then
                      -- Manage start of new packet
                      for sop_port in g_num_egr_ports-1 downto 0 loop
                        if(sop_port = i_src_pkt_attr.egr_port) then
                          sop(sop_port) <= '1';
                          egr_port_select <= to_unsigned(sop_port,egr_port_select'length);
                          for seg in c_num_segs-1 downto 0 loop
                            if(v_sop_index = to_unsigned(seg,v_eop_index'length)) then
                              output_map(sop_port)(seg downto 0) <= (others=>'1');
                            end if;
                          end loop;
                        end if;
                      end loop;
                    end if;
                  end loop;
                else
                  -- EOP without pkt_attr_valid (no packet or dropping packet)
                  -- Either way, need to go back to idle
                  output_state <= idle;
                  -- v_sop=true without pkt_attr_valid --> increment drop count
                  if(v_sop) then
                    o_drop <= '1';
                  end if;
                end if;
              else
                -- Not the end of packet
                -- All segments valid
                for egr_port in g_num_egr_ports-1 downto 0 loop
                  if(egr_port_select = egr_port) then
                    output_map(egr_port) <= (others=>'1'); -- Can be overridden below on EOP cycle
                  end if;
                end loop;
              end if;
            end if;
        end case;

        for egr_port in g_num_egr_ports-1 downto 0 loop
          o_dest_seg_bus_if(egr_port).valid <= '0'; -- DEFAULT
          o_dest_pkt_attr_valid(egr_port) <= '0'; -- DEFAULT
          if(sop(egr_port)='1') then
            o_dest_pkt_attr_valid(egr_port) <= src_pkt_attr_valid_reg;
            o_dest_pkt_attr(egr_port) <= src_pkt_attr_reg;
          end if;

          o_dest_seg_bus_if(egr_port).valid     <= '0'; -- DEFAULT
          o_dest_seg_bus_if(egr_port).inframe   <= (c_num_segs-1 downto 0=>'0'); -- DEFAULT
          o_dest_seg_bus_if(egr_port).data      <= (c_num_segs-1 downto 0=>(c_seg_width_bits-1 downto 0=>'0')); -- DEFAULT
          o_dest_seg_bus_if(egr_port).eop_empty <= (c_num_segs-1 downto 0=>(c_eop_empty_bits-1 downto 0=>'0')); -- DEFAULT
          o_dest_pkt_abort(egr_port)            <= (c_num_segs-1 downto 0=>'0'); -- DEFAULT
          for seg in c_num_segs-1 downto 0 loop
            if(output_map(egr_port)(seg)='1') then
              o_dest_seg_bus_if(egr_port).valid          <= '1';
              o_dest_seg_bus_if(egr_port).inframe(seg)   <= src_seg_bus_if_ctrl.inframe(seg);
              o_dest_seg_bus_if(egr_port).data(seg)      <= src_seg_bus_if_data(seg);
              o_dest_seg_bus_if(egr_port).eop_empty(seg) <= src_seg_bus_if_ctrl.eop_empty(seg);
              o_dest_pkt_abort(egr_port)(seg)            <= src_pkt_abort_reg(seg);
            end if;
          end loop;
        end loop;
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
      src_seg_bus_if_data <= i_src_seg_bus_if.data;
    end if;
  end process;
end architecture;