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

entity axis_width_adapter_1_0 is
  GENERIC
  (
    g_input_width_tdata       : natural ;  -- NOTE TSTRB, are NOT supported by this block and are not handled, output TSTRB will be '1' and input TSTRB will be ignored.   A wrapper for this block or a derivative could be made to support those signals
                                                -- Because this block can support non-standard sizes (eg 18 bits), the block will round up TSTRB/TKEEP to next higher multiple of 8
                                                -- we will never use TSTRB (always set to '1') on output, and ignored on input.  But output Tkeep will be set based on used bits.
                                                
    g_output_width_tdata      : natural ;
    --g_input_has_start         : boolean := false;
    g_input_uses_tkeep        : boolean := false;  -- only supported in multiple of 8 input/output, other tkeep is assumed all '1'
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
     
      o_width_adapt_error : out std_logic;
      o_out_fifo_ovf    : out std_logic;   -- Out fifo overflow flag  on cclk
      o_data_fifo_uf    : out std_logic;   -- Data fifo underflow on cclk
      o_data_fifo_ovf   : out std_logic   -- Data fifo overflow flag  on wclk
   );
end axis_width_adapter_1_0;

architecture axis_width_adapter_1_0_arch of axis_width_adapter_1_0 is



constant c_reg_size         : integer := 2*maximum(g_input_width_tdata,g_output_width_tdata);


signal tready               : std_logic;
signal worker_tvalid_qual   : std_logic;
constant c_out_tstrb_tkeep_length       : integer := integer(ceil(real(g_output_width_tdata)/8.0)); -- this might not be correct if c_data_length isn't a multiple of 8... think before changing c_data_length....

signal d_to_buffer          : t_axi_s_c_to_w(tdata(g_output_width_tdata-1 downto 0),tstrb(c_out_tstrb_tkeep_length-1 downto 0),tkeep(c_out_tstrb_tkeep_length-1 downto 0),tid(i_worker_axis.tid'length-1 downto 0),tuser(i_worker_axis.tuser'length-1 downto 0),tdest(i_worker_axis.tdest'length-1 downto 0));
signal d_to_buffer_d1       : t_axi_s_c_to_w(tdata(g_output_width_tdata-1 downto 0),tstrb(c_out_tstrb_tkeep_length-1 downto 0),tkeep(c_out_tstrb_tkeep_length-1 downto 0),tid(i_worker_axis.tid'length-1 downto 0),tuser(i_worker_axis.tuser'length-1 downto 0),tdest(i_worker_axis.tdest'length-1 downto 0));
signal buffer_axis_to_logic : t_axi_s_w_to_c;
constant c_outdatabuff_datasize : integer := maximum(64,2*integer(8.0*(real(i_worker_axis.tdata'length)/real(d_to_buffer.tdata'length))));
constant c_outdatabuff_afullt   : integer := maximum(16,2*integer(4.0*(real(i_worker_axis.tdata'length)/real(d_to_buffer.tdata'length))));

begin
o_worker_axis.tready    <= tready;
worker_tvalid_qual      <= tready and i_worker_axis.tvalid;


width_mode_generate : if g_input_width_tdata=36 and g_output_width_tdata=32 and g_input_uses_tkeep=false generate -- it may be beneficial to write special case width converters for some cases.
  in36out32_notkeep : block
  signal start_flag           : std_logic;
  signal cache_data           : std_logic_vector(g_output_width_tdata-1 downto 0);
  signal tready_int           : std_logic;
  signal packer_mux_stateS    : integer range 0 to 16; -- @suppress "Signal packer_mux_stateS is never read"
  begin
    tready <= buffer_axis_to_logic.tready and tready_int;
    o_width_adapt_error <= '0';
    width_adpt_proc : process (i_clk)
    variable packer_mux_state     : integer range 0 to 16;
    begin
      if rising_edge(i_clk) then
        if worker_tvalid_qual='1' and start_flag='1' then
          packer_mux_state := 0;
        end if;
        d_to_buffer.tvalid            <= '0';
        d_to_buffer.tlast             <= '0';
        d_to_buffer.tkeep             <= (others => '1');
        d_to_buffer.tstrb             <= (others => '1');
        d_to_buffer.tstart            <= '0';
        if worker_tvalid_qual='1' or packer_mux_state>7 then
          case packer_mux_state is
            when 0 =>
              tready_int              <= '1';
              d_to_buffer.tdata       <= i_worker_axis.tdata(g_output_width_tdata-1 downto 0); 
              cache_data              <= (others => '0');
              cache_data(3 downto 0)  <= i_worker_axis.tdata(35 downto 32);
              d_to_buffer.tstart      <= '0';
              start_flag              <= '0';
              if start_flag='1' then
                d_to_buffer.tstart    <= '1';
                d_to_buffer.tdest     <= i_worker_axis.tdest;
                d_to_buffer.tid       <= i_worker_axis.tid;
                d_to_buffer.tuser     <= i_worker_axis.tuser;
              end if;
              if i_worker_axis.tlast='1' then
                packer_mux_state      := packer_mux_state+9;
                tready_int            <= '0'; -- in the last word case, we really must insert an invalid case.
              else
                packer_mux_state      := packer_mux_state + 1;
              end if;
              d_to_buffer.tvalid      <= '1';
            when 1|2|3|4|5|6|7 =>
              if packer_mux_state=7 then
                tready_int            <= '0';  -- state cache 32-bits of data, which means we really can't process a data word in next cycle
              else
                tready_int            <= '1';
              end if;
              cache_data              <= (others => '0');
              -- packet_mux_state is effectively the number of nibble of cache_data to use
              d_to_buffer.tdata       <= i_worker_axis.tdata((8-packer_mux_state)*4-1 downto 0) & cache_data(packer_mux_state*4-1 downto 0);
              --d_to_buffer.tdata       <= i_worker_axis.tdata(27 downto 0) & cache_data(3 downto 0);
              cache_data(packer_mux_state*4+3 downto 0)  <= i_worker_axis.tdata(35 downto (8-packer_mux_state)*4);
              if i_worker_axis.tlast='1' then
                packer_mux_state      := packer_mux_state+9;
                tready_int            <= '0'; -- in the last word case, we really must insert an invalid case.
              else
                packer_mux_state      := packer_mux_state + 1;
              end if;
              d_to_buffer.tvalid      <= '1';
            when 8 =>
              tready_int              <= '1';
              -- this is the terminal case for 8 words in, with 8th word not having tlast
              -- the data we need to output is in the cache, and we should not set the start_flag
              d_to_buffer.tdata       <= cache_data;
              packer_mux_state        := 0;
              d_to_buffer.tvalid      <= '1';
            when 9|10 =>
              start_flag              <= '1';
              tready_int              <= '1';
              -- this is the terminal case for 8 words in, with 8th word not having tlast
              -- the data we need to output is in the cache, and we should not set the start_flag
              d_to_buffer.tdata       <= cache_data;
              d_to_buffer.tkeep       <= std_logic_vector(to_unsigned(1,d_to_buffer.tkeep'length)); --1
              d_to_buffer.tlast       <= '1';
              packer_mux_state        := 0;
              d_to_buffer.tvalid      <= '1';
            when 11|12 =>
              start_flag              <= '1';
              tready_int              <= '1';
              -- this is the terminal case for 8 words in, with 8th word not having tlast
              -- the data we need to output is in the cache, and we should not set the start_flag
              d_to_buffer.tdata       <= cache_data;
              d_to_buffer.tkeep       <= std_logic_vector(to_unsigned(3,d_to_buffer.tkeep'length));
              d_to_buffer.tlast       <= '1';
              packer_mux_state        := 0;
              d_to_buffer.tvalid      <= '1';
            when 13|14 =>
              start_flag              <= '1';
              tready_int              <= '1';
              -- this is the terminal case for 8 words in, with 8th word not having tlast
              -- the data we need to output is in the cache, and we should not set the start_flag
              d_to_buffer.tdata       <= cache_data;
              d_to_buffer.tkeep       <= std_logic_vector(to_unsigned(7,d_to_buffer.tkeep'length));
              d_to_buffer.tlast       <= '1';
              packer_mux_state        := 0;
              d_to_buffer.tvalid      <= '1';
            when 15|16 =>
              start_flag              <= '1';
              tready_int              <= '1';
              -- this is the terminal case for 8 words in, with 8th word not having tlast
              -- the data we need to output is in the cache, and we should not set the start_flag
              d_to_buffer.tdata       <= cache_data;
              d_to_buffer.tkeep       <= std_logic_vector(to_unsigned(15,d_to_buffer.tkeep'length));
              d_to_buffer.tlast       <= '1';
              packer_mux_state        := 0;
              d_to_buffer.tvalid      <= '1';
          end case;
        end if;
        packer_mux_stateS             <= packer_mux_state;
        d_to_buffer_d1                <= d_to_buffer;
        if i_reset='1' then
          packer_mux_state            := 0;
          packer_mux_stateS           <= 0;
          start_flag                  <= '1';
          d_to_buffer.tvalid          <= '0';
          d_to_buffer_d1.tvalid       <= '0';
          tready_int                  <= '1';
        end if;
      end if;
    end process;

    out_buffer : entity siriushdl.axis_buffer_1_0
      generic map(
        g_data_buffsize           => c_outdatabuff_datasize,
        g_meta_buffsize           => 16,
        g_data_almost_full_thresh => c_outdatabuff_afullt,
        g_meta_almost_full_thresh => 8,
        g_axi_mode_input          => false,
        g_axi_mode_output         => True,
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
        i_w00_axis      => d_to_buffer_d1,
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




  end block in36out32_notkeep;
elsif (g_output_width_tdata=16) and (g_input_width_tdata=36) generate
  in36out16_notkeep : block
  signal start_flag           : std_logic;
  signal cache_data           : std_logic_vector(35 downto 0);
  signal tready_int           : std_logic;
  signal packer_mux_stateS    : integer range 0 to 11; -- @suppress "Signal packer_mux_stateS is never read"
  signal tlast_latch          : std_logic;
  begin
    tready <= buffer_axis_to_logic.tready and tready_int;
    o_width_adapt_error <= '0';
    width_adpt_proc : process (i_clk)
    variable packer_mux_state     : integer range 0 to 11;
    begin
      if rising_edge(i_clk) then
        if worker_tvalid_qual='1' and start_flag='1' then
          packer_mux_state := 0;
        end if;
        d_to_buffer.tvalid            <= '0';
        d_to_buffer.tlast             <= '0';
        d_to_buffer.tkeep             <= (others => '1');
        d_to_buffer.tstrb             <= (others => '1');
        d_to_buffer.tstart            <= '0';
        if worker_tvalid_qual='1' or packer_mux_state>3 then
          case packer_mux_state is
            when 0 => -- 0 bits in cache
              tready_int              <= '0';  -- we have a full extra word so we need to use it.
              d_to_buffer.tdata       <= i_worker_axis.tdata(15 downto 0);  -- @suppress "Incorrect array size in assignment: expected (<g_output_width_tdata>) but was (<16>)"
              cache_data(19 downto 0) <= i_worker_axis.tdata(35 downto 16);

              start_flag              <= '0';
              tlast_latch             <= i_worker_axis.tlast;  -- we have to handle this later, not here.
              if start_flag='1' then
                d_to_buffer.tstart    <= '1';
                d_to_buffer.tdest     <= i_worker_axis.tdest;

                d_to_buffer.tid       <= i_worker_axis.tid;
                d_to_buffer.tuser     <= i_worker_axis.tuser;
              end if;
              packer_mux_state        := 4;
              d_to_buffer.tvalid      <= '1';
            when 1|2|3 =>
              -- we have some data in the cache still  (4/8/12) bits.
              -- with the new 36-bits
              -- we have 40/44/48 bits
              -- so the cache will end up with:
              -- 24,28, or 32 bits when we exist this group of states.
              tready_int              <= '0';
              d_to_buffer.tdata       <= i_worker_axis.tdata(((4-packer_mux_state)*4)-1 downto 0) & cache_data((packer_mux_state)*4-1 downto 00); -- @suppress "Incorrect array size in assignment: expected (<g_output_width_tdata>) but was (<16>)"
              tlast_latch             <= i_worker_axis.tlast;  -- we have to handle this later, not here.
              
              d_to_buffer.tvalid      <= '1';
              if packer_mux_state=1 then
                cache_data(23 downto 0) <= i_worker_axis.tdata(35 downto 12);
              elsif packer_mux_state=2 then
                cache_data(27 downto 0) <= i_worker_axis.tdata(35 downto 08);
              else
                cache_data(31 downto 0) <= i_worker_axis.tdata(35 downto 04);
              end if;
              packer_mux_state        := packer_mux_state+4;
            when 4|5|6|7|8 =>
              --20/24/28/32/16 bits in cache!
              tready_int              <= '1';
              d_to_buffer.tdata       <= cache_data(15 downto 0); -- @suppress "Incorrect array size in assignment: expected (<g_output_width_tdata>) but was (<16>)"
              cache_data              <= std_logic_vector(shift_right(unsigned(cache_data),16));
              d_to_buffer.tvalid      <= '1';
              if packer_mux_state=7 then
                -- 32 bits in cache... We have to loop strangley
                packer_mux_state      := 8; 
                tready_int            <= '0';
              elsif tlast_latch='1' then
                if packer_mux_state=8 then  -- we don't have to get rid of any bits. so handle end of packet
                  packer_mux_state    := 0;
                  d_to_buffer.tlast   <= tlast_latch;
                  tready_int          <= '1';
                  start_flag          <= '1';
                else
                  packer_mux_state    := packer_mux_state+5;
                  tready_int            <= '0';
                end if;
              else
                if packer_mux_state=8 then
                  packer_mux_state    := 0; -- we've used all the data in the cache and are at base-case
                else
                  packer_mux_state    := packer_mux_state-3; -- we have spare bits! state 4/5/6 result in 4/8 or 12 extra bits go back relevant cases to handle
                end if;
              end if;
            when 9|10|11 =>
              --4,8,12 bits in cache and we're ending handle appropriately 
              d_to_buffer.tdata       <= (others => '0');
              d_to_buffer.tdata((packer_mux_state-9)*4+3 downto 0) <= cache_data((packer_mux_state-9)*4+3 downto 00);
              d_to_buffer.tvalid      <= '1';
              d_to_buffer.tlast       <= '1';
              d_to_buffer.tkeep       <= (others => '0');
              d_to_buffer.tkeep(0)    <= '1';
              if packer_mux_state>10 then
                d_to_buffer.tkeep(1)  <= '1';
              end if;
              tready_int              <= '1';
              packer_mux_state        := 0;
              start_flag              <= '1';
          end case;
        end if;
        packer_mux_stateS             <= packer_mux_state;
        d_to_buffer_d1                <= d_to_buffer;
        if i_reset='1' then
          packer_mux_state            := 0;
          packer_mux_stateS           <= 0;
          start_flag                  <= '1';
          d_to_buffer.tvalid          <= '0';
          d_to_buffer_d1.tvalid       <= '0';
          tready_int                  <= '1';
        end if;
      end if;
    end process;

    out_buffer : entity siriushdl.axis_buffer_1_0
      generic map(
        g_data_buffsize           => c_outdatabuff_datasize,
        g_meta_buffsize           => 16,
        g_data_almost_full_thresh => c_outdatabuff_afullt,
        g_meta_almost_full_thresh => 8,
        g_axi_mode_input          => false,
        g_axi_mode_output         => True,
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
        i_w00_axis      => d_to_buffer_d1,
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




  end block in36out16_notkeep;
elsif (g_output_width_tdata=192) and (g_input_width_tdata=480) and g_input_uses_tkeep=false generate
  in480out192_notkeep : block
  signal start_flag           : std_logic;
  signal cache_data           : std_logic_vector(g_input_width_tdata-1 downto 0);
  signal tready_int           : std_logic;
  signal schedule_tlast       : std_logic;
  signal packer_mux_stateS    : integer range 0 to 4; -- @suppress "Signal packer_mux_stateS is never read"
  begin
    tready <= buffer_axis_to_logic.tready and tready_int;
    o_width_adapt_error <= '0';
    width_adpt_proc : process (i_clk)
    variable packer_mux_state     : integer range 0 to 4;
    begin
      if rising_edge(i_clk) then
        if worker_tvalid_qual='1' and start_flag='1' then
          packer_mux_state := 0;
        end if;
        d_to_buffer.tvalid            <= '0';
        d_to_buffer.tlast             <= '0';
        d_to_buffer.tkeep             <= (others => '1');
        d_to_buffer.tstrb             <= (others => '1');
        d_to_buffer.tstart            <= '0';
        case packer_mux_state is
          when 0 =>
            tready_int                <= '1';
            if worker_tvalid_qual='1' then
              tready_int              <= '0';
              d_to_buffer.tdata       <= i_worker_axis.tdata(g_output_width_tdata-1 downto 0); 
              cache_data              <= i_worker_axis.tdata;
              d_to_buffer.tstart      <= '0';
              start_flag              <= '0';
              schedule_tlast          <= i_worker_axis.tlast;
              if start_flag='1' then
                d_to_buffer.tstart    <= '1';
                d_to_buffer.tdest     <= i_worker_axis.tdest;
                d_to_buffer.tid       <= i_worker_axis.tid;
                d_to_buffer.tuser     <= i_worker_axis.tuser;
              end if;
              packer_mux_state        := packer_mux_state + 1;
              d_to_buffer.tvalid      <= '1';
            end if;
          when 1 =>
            -- consume the extra word
            d_to_buffer.tdata         <= cache_data(383 downto 384-g_output_width_tdata);
            d_to_buffer.tvalid        <= '1';
            d_to_buffer.tstart        <= '0';
            d_to_buffer.tlast         <= schedule_tlast;
            if schedule_tlast='1' then
              -- we are aborting on the partial word, due to the last flag!
              report "Odd packet length in 480 in 192 axi width adapt! data may be lost" severity warning;
              packer_mux_state        := 0;
              start_flag              <= '1';
            end if;
            -- we need more data next cycle so release tready!
            tready_int                <= '1';
            packer_mux_state          := packer_mux_state + 1;
          when 2 =>
            if worker_tvalid_qual='1' then
              tready_int              <= '0';
              d_to_buffer.tdata       <= i_worker_axis.tdata(95 downto 0) & cache_data(479 downto 384);    -- @suppress "Incorrect array size in assignment: expected (<g_output_width_tdata>) but was (<192>)"
              d_to_buffer.tvalid      <= '1';
              cache_data              <= i_worker_axis.tdata;
              schedule_tlast          <= i_worker_axis.tlast;
              packer_mux_state        := packer_mux_state + 1;
            end if;
          when 3 =>
            tready_int                <= '0';
            d_to_buffer.tdata         <= cache_data(287 downto 288-g_output_width_tdata);
            d_to_buffer.tvalid        <= '1';
            d_to_buffer.tstart        <= '0'; 
            packer_mux_state          := packer_mux_state + 1;
          when 4 =>
            tready_int                <= '1';
            d_to_buffer.tdata         <= cache_data(479 downto 480-g_output_width_tdata);
            d_to_buffer.tvalid        <= '1';
            d_to_buffer.tstart        <= '0';
            d_to_buffer.tlast         <= schedule_tlast;
            packer_mux_state          := 0;
            if schedule_tlast='1' then
              start_flag              <= '1';
            end if;
            -- here we consume the last input word of the group and prepare for the next word
          end case;
        packer_mux_stateS             <= packer_mux_state;
        d_to_buffer_d1                <= d_to_buffer;
        if i_reset='1' then
          packer_mux_state            := 0;
          packer_mux_stateS           <= 0;
          start_flag                  <= '1';
          d_to_buffer.tvalid          <= '0';
          d_to_buffer_d1.tvalid       <= '0';
          tready_int                  <= '1';
        end if;
      end if;
    end process;

    out_buffer : entity siriushdl.axis_buffer_1_0
      generic map(
        g_data_buffsize           => c_outdatabuff_datasize,
        g_meta_buffsize           => 16,
        g_data_almost_full_thresh => c_outdatabuff_afullt,
        g_meta_almost_full_thresh => 8,
        g_axi_mode_input          => false,
        g_axi_mode_output         => True,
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
        i_w00_axis      => d_to_buffer_d1,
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




  end block in480out192_notkeep;
elsif (g_output_width_tdata=512) and (g_input_width_tdata=192) and g_input_uses_tkeep=false generate
  in192out512_notkeep : block
  signal start_flag           : std_logic;
  signal cache_data           : std_logic_vector(g_input_width_tdata-1 downto 0);
  signal tready_int           : std_logic;
  signal schedule_tlast       : std_logic;
  signal packer_mux_stateS    : integer range 0 to 7; -- @suppress "signal packer_mux_stateS is never read" -- @suppress "Signal packer_mux_stateS is never read"
  begin
    tready <= buffer_axis_to_logic.tready and tready_int;
    o_width_adapt_error <= '0';
    width_adpt_proc : process (i_clk)
    variable packer_mux_state     : integer range 0 to 7;
    begin
      if rising_edge(i_clk) then
        if worker_tvalid_qual='1' and i_worker_axis.tstart='1' then
          packer_mux_state := 0;
        end if;
        d_to_buffer.tvalid            <= '0';
        d_to_buffer.tlast             <= '0';
        d_to_buffer.tkeep             <= (others => '1');
        d_to_buffer.tstrb             <= (others => '1');
        d_to_buffer.tstart            <= '0';
        case packer_mux_state is
          when 0 => --word goes into 191:000, end if last.
            tready_int                                            <= '1';

            if worker_tvalid_qual='1' then
              d_to_buffer.tdata                                   <= (others => '0');
              d_to_buffer.tdata(191 downto 0)                     <= i_worker_axis.tdata;
              d_to_buffer.tstart                                  <= '0';
              --start_flag                                          <= '0';
              d_to_buffer.tlast                                   <= i_worker_axis.tlast;
              if i_worker_axis.tlast='1' then
                start_flag                                        <= '1';
                packer_mux_state                                  := 0;
                d_to_buffer.tkeep(63 downto 24)                   <=(others => '0');
                d_to_buffer.tvalid                                <= '1';
              else
                packer_mux_state                                  := packer_mux_state + 1;
              end if;
              if start_flag='1' then -- start flag get's scheduled by tlast
                d_to_buffer.tstart                                <= '1';
                d_to_buffer.tdest                                 <= i_worker_axis.tdest;
                d_to_buffer.tid                                   <= i_worker_axis.tid;
                d_to_buffer.tuser                                 <= i_worker_axis.tuser;
              end if;
            end if;
          when 1 => --word goes into 383:192, end if last.
            tready_int                                            <= '1';
            if worker_tvalid_qual='1' then
              d_to_buffer.tdata(383 downto 192)                   <= i_worker_axis.tdata; 
              d_to_buffer.tstart                                <= start_flag;
              --start_flag                                          <= '0';
              d_to_buffer.tlast                                   <= i_worker_axis.tlast;
              if i_worker_axis.tlast='1' then
                start_flag                                        <= '1';
                packer_mux_state                                  := 0;
                d_to_buffer.tkeep(63 downto 48)                   <=(others => '0');
                d_to_buffer.tvalid                                <= '1';
              else
                packer_mux_state                                  := packer_mux_state + 1;
              end if;
            end if;
          when 2 => --word goes into 511:384, with top bits going into cache data
            tready_int                                            <= '1';
            if worker_tvalid_qual='1' then
              d_to_buffer.tdata(511 downto 384)                   <= i_worker_axis.tdata(127 downto 0); 
              cache_data(63 downto 0)                             <= i_worker_axis.tdata(191 downto 128);
              d_to_buffer.tstart                                  <= start_flag;
              start_flag                                          <= '0';
              schedule_tlast                                      <= i_worker_axis.tlast;
              tready_int                                          <= not i_worker_axis.tlast; -- if packing isn't continueing we still have to consume the stored word, give us a cycle to do so.
              d_to_buffer.tvalid                                  <= '1';
              packer_mux_state                                    := packer_mux_state + 1;
            end if;
          when 3 =>
            tready_int                                            <= '1';
            if schedule_tlast='1' then 
              -- we need to output the last word which happens regardless of if there's valid data (which there shouldn't be since tready='0')
              d_to_buffer.tdata                                   <= (others => '0');
              d_to_buffer.tdata(63 downto 0)                      <= cache_data(63 downto 0);
              d_to_buffer.tstart                                  <= '0';
              d_to_buffer.tlast                                   <= '1';
              d_to_buffer.tkeep(7 downto 0)                       <= (others => '1');
              d_to_buffer.tkeep(63 downto 8)                      <= (others => '0');
              start_flag                                          <= '1';
              packer_mux_state                                    := 0;
              d_to_buffer.tvalid                                  <= '1';
            else -- we need to consume the cache data AND capture new data
              if worker_tvalid_qual='1' then
                d_to_buffer.tdata                                 <= (others => '0');
                d_to_buffer.tdata(63 downto 0)                    <= cache_data(63 downto 0);
                d_to_buffer.tdata(255 downto 64)                  <= i_worker_axis.tdata;
                d_to_buffer.tstart                                <= '0';
                start_flag                                        <= '0';
                d_to_buffer.tlast                                 <= i_worker_axis.tlast;
                if i_worker_axis.tlast='1' then
                  start_flag                                      <= '1';
                  packer_mux_state                                := 0;
                  d_to_buffer.tkeep(63 downto 32)                 <=(others => '0');
                  d_to_buffer.tvalid                              <= '1';
                else
                  packer_mux_state                                := packer_mux_state + 1;
                end if;
              end if;          
            end if;
      
          when 4 =>
            tready_int                                            <= '1';
            if worker_tvalid_qual='1' then
              d_to_buffer.tdata(447 downto 256)                   <= i_worker_axis.tdata; 
              d_to_buffer.tstart                                  <= '0';
              start_flag                                          <= '0';
              d_to_buffer.tlast                                   <= i_worker_axis.tlast;
              if i_worker_axis.tlast='1' then
                start_flag                                        <= '1';
                packer_mux_state                                  := 0;
                d_to_buffer.tkeep(63 downto 56)                   <=(others => '0');
                d_to_buffer.tvalid                                <= '1';
              else
                packer_mux_state                                  := packer_mux_state + 1;
              end if;
            end if;
          when 5 =>
            tready_int                                            <= '1';
            if worker_tvalid_qual='1' then
              d_to_buffer.tdata(511 downto 448)                   <= i_worker_axis.tdata(63 downto 0); 
              cache_data(127 downto 0)                            <= i_worker_axis.tdata(191 downto 64);
              d_to_buffer.tstart                                  <= '0';
              start_flag                                          <= '0';
              schedule_tlast                                      <= i_worker_axis.tlast;
              tready_int                                          <= not i_worker_axis.tlast; -- if packing isn't continueing we still have to consume the stored word, give us a cycle to do so.
              d_to_buffer.tvalid                                  <= '1';
              packer_mux_state                                    := packer_mux_state + 1;
            end if;
          when 6 =>
            tready_int                                            <= '1';
            if schedule_tlast='1' then 
              -- we need to output the last word which happens regardless of if there's valid data (which there shouldn't be since tready='0')
              d_to_buffer.tdata                                   <= (others => '0');
              d_to_buffer.tdata(127 downto 0)                     <= cache_data(127 downto 0);
              d_to_buffer.tstart                                  <= '0';
              d_to_buffer.tlast                                   <= '1';
              d_to_buffer.tkeep(15 downto 0)                      <= (others => '1');
              d_to_buffer.tkeep(63 downto 16)                     <= (others => '0');
              start_flag                                          <= '1';
              packer_mux_state                                    := 0;
              d_to_buffer.tvalid                                  <= '1';
            else -- we need to consume the cache data AND capture new data
              if worker_tvalid_qual='1' then
                d_to_buffer.tdata                                 <= (others => '0');
                d_to_buffer.tdata(127 downto 0)                   <= cache_data(127 downto 0);
                d_to_buffer.tdata(319 downto 128)                 <= i_worker_axis.tdata;
                d_to_buffer.tstart                                <= '0';
                start_flag                                        <= '0';
                d_to_buffer.tlast                                 <= i_worker_axis.tlast;
                if i_worker_axis.tlast='1' then
                  start_flag                                      <= '1';
                  packer_mux_state                                := 0;
                  d_to_buffer.tkeep(63 downto 40)                 <=(others => '0');
                  d_to_buffer.tvalid                              <= '1';
                else
                  packer_mux_state                                := packer_mux_state + 1;
                end if;
              end if; 
            end if;
          when 7 =>
            tready_int                                            <= '1';
            if worker_tvalid_qual='1' then
              d_to_buffer.tdata(511 downto 320)                   <= i_worker_axis.tdata; 
              d_to_buffer.tstart                                  <= '0';
              start_flag                                          <= '0';
              d_to_buffer.tlast                                   <= i_worker_axis.tlast;
              d_to_buffer.tvalid                                  <= '1';
              packer_mux_state                                    := 0;
              if i_worker_axis.tlast='1' then
                start_flag                                        <= '1';
              end if;
            end if;                        
          end case;
        packer_mux_stateS             <= packer_mux_state;
        d_to_buffer_d1                                            <= d_to_buffer;
        if i_reset='1' then
          packer_mux_state            := 0;
          packer_mux_stateS           <= 0;
          start_flag                  <= '1';
          d_to_buffer.tvalid          <= '0';
          d_to_buffer_d1.tvalid       <= '0';
          tready_int                  <= '1';
        end if;
      end if;
    end process;

    out_buffer : entity siriushdl.axis_buffer_1_0
      generic map(
        g_data_buffsize           => c_outdatabuff_datasize,
        g_meta_buffsize           => 16,
        g_data_almost_full_thresh => c_outdatabuff_afullt,
        g_meta_almost_full_thresh => 8,
        g_axi_mode_input          => false,
        g_axi_mode_output         => True,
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
        i_w00_axis      => d_to_buffer_d1,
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




  end block in192out512_notkeep;
  elsif (g_output_width_tdata=512) and (g_input_width_tdata=288) and g_input_uses_tkeep=false generate
    in288out512_notkeep : block
    signal start_flag           : std_logic;
    signal cache_data           : std_logic_vector(g_input_width_tdata-1 downto 0);
    signal tready_int           : std_logic;
    signal schedule_tlast       : std_logic;
    signal packer_mux_stateS    : integer range 0 to 15; -- @suppress "signal packer_mux_stateS is never read" -- @suppress "Signal packer_mux_stateS is never read"
    begin
      tready <= buffer_axis_to_logic.tready and tready_int;
      o_width_adapt_error <= '0';
      width_adpt_proc : process (i_clk)
      variable packer_mux_state     : integer range 0 to 15;
      begin
        if rising_edge(i_clk) then
          if worker_tvalid_qual='1' and i_worker_axis.tstart='1' then
            packer_mux_state := 0;
          end if;
          d_to_buffer.tvalid            <= '0';
          d_to_buffer.tlast             <= '0';
          d_to_buffer.tkeep             <= (others => '1');
          d_to_buffer.tstrb             <= (others => '1');
          d_to_buffer.tstart            <= '0';
          case packer_mux_state is
            when 0 => --word goes into 287:000, end if last.
              tready_int                                            <= '1';
  
              if worker_tvalid_qual='1' then
                d_to_buffer.tdata                                   <= (others => '0');
                d_to_buffer.tdata(287 downto 0)                     <= i_worker_axis.tdata;
                d_to_buffer.tstart                                  <= '0';
                --start_flag                                          <= '0';
                d_to_buffer.tlast                                   <= i_worker_axis.tlast;
                if i_worker_axis.tlast='1' then
                  start_flag                                        <= '1';
                  packer_mux_state                                  := 0;
                  d_to_buffer.tkeep(63 downto 36)                   <=(others => '0');
                  d_to_buffer.tvalid                                <= '1';
                else
                  packer_mux_state                                  := packer_mux_state + 1;
                end if;
                if start_flag='1' then -- start flag get's scheduled by tlast
                  d_to_buffer.tstart                                <= '1';
                  d_to_buffer.tdest                                 <= i_worker_axis.tdest;
                  d_to_buffer.tid                                   <= i_worker_axis.tid;
                  d_to_buffer.tuser                                 <= i_worker_axis.tuser;
                end if;
              end if;
            when 1 => --word goes into 511:288, with top bits going into cache data
              tready_int                                            <= '1';
              if worker_tvalid_qual='1' then
                d_to_buffer.tdata(511 downto 288)                   <= i_worker_axis.tdata(223 downto 0); 
                cache_data(63 downto 0)                             <= i_worker_axis.tdata(287 downto 224);
                d_to_buffer.tstart                                  <= start_flag;
                start_flag                                          <= '0';
                schedule_tlast                                      <= i_worker_axis.tlast;
                tready_int                                          <= not i_worker_axis.tlast; -- if packing isn't continueing we still have to consume the stored word, give us a cycle to do so.
                d_to_buffer.tvalid                                  <= '1';
                packer_mux_state                                    := packer_mux_state + 1;
              end if;
            when 2 =>
              tready_int                                            <= '1';
              if schedule_tlast='1' then 
                -- we need to output the last word which happens regardless of if there's valid data (which there shouldn't be since tready='0')
                d_to_buffer.tdata                                   <= (others => '0');
                d_to_buffer.tdata(63 downto 0)                      <= cache_data(63 downto 0);
                d_to_buffer.tstart                                  <= '0';
                d_to_buffer.tlast                                   <= '1';
                d_to_buffer.tkeep(63 downto 8)                      <= (others => '0');
                start_flag                                          <= '1';
                packer_mux_state                                    := 0;
                schedule_tlast                                      <= '0';
                d_to_buffer.tvalid                                  <= '1';
              else -- we need to consume the cache data AND capture new data
                if worker_tvalid_qual='1' then
                  d_to_buffer.tdata                                 <= (others => '0');
                  d_to_buffer.tdata(63 downto 0)                    <= cache_data(63 downto 0);
                  d_to_buffer.tdata(351 downto 64)                  <= i_worker_axis.tdata;
                  d_to_buffer.tstart                                <= '0';
                  start_flag                                        <= '0';
                  d_to_buffer.tlast                                 <= i_worker_axis.tlast;
                  if i_worker_axis.tlast='1' then
                    start_flag                                      <= '1';
                    packer_mux_state                                := 0;
                    d_to_buffer.tkeep(63 downto 44)                 <=(others => '0');
                    d_to_buffer.tvalid                              <= '1';
                  else
                    packer_mux_state                                := packer_mux_state + 1;
                  end if;
                end if;          
              end if;
            when 3 =>
              tready_int                                            <= '1';
              if worker_tvalid_qual='1' then
                d_to_buffer.tdata(511 downto 352)                   <= i_worker_axis.tdata(159 downto 0); 
                cache_data(127 downto 0)                            <= i_worker_axis.tdata(287 downto 160);
                d_to_buffer.tstart                                  <= '0';
                start_flag                                          <= '0';
                schedule_tlast                                      <= i_worker_axis.tlast;
                tready_int                                          <= not i_worker_axis.tlast; -- if packing isn't continueing we still have to consume the stored word, give us a cycle to do so.
                d_to_buffer.tvalid                                  <= '1';
                packer_mux_state                                    := packer_mux_state + 1;
              end if;
            when 4 =>
              tready_int                                            <= '1';
              if schedule_tlast='1' then 
                -- we need to output the last word which happens regardless of if there's valid data (which there shouldn't be since tready='0')
                d_to_buffer.tdata                                   <= (others => '0');
                d_to_buffer.tdata(127 downto 0)                     <= cache_data(127 downto 0);
                d_to_buffer.tstart                                  <= '0';
                d_to_buffer.tlast                                   <= '1';
                d_to_buffer.tkeep(63 downto 16)                     <= (others => '0');
                start_flag                                          <= '1';
                packer_mux_state                                    := 0;
                schedule_tlast                                      <= '0';
                d_to_buffer.tvalid                                  <= '1';
              else -- we need to consume the cache data AND capture new data
                if worker_tvalid_qual='1' then
                  d_to_buffer.tdata                                 <= (others => '0');
                  d_to_buffer.tdata(127 downto 0)                   <= cache_data(127 downto 0);
                  d_to_buffer.tdata(415 downto 128)                 <= i_worker_axis.tdata;
                  d_to_buffer.tstart                                <= '0';
                  start_flag                                        <= '0';
                  d_to_buffer.tlast                                 <= i_worker_axis.tlast;
                  if i_worker_axis.tlast='1' then
                    start_flag                                      <= '1';
                    packer_mux_state                                := 0;
                    d_to_buffer.tkeep(63 downto 52)                 <=(others => '0');
                    d_to_buffer.tvalid                              <= '1';
                  else
                    packer_mux_state                                := packer_mux_state + 1;
                  end if;
                end if;          
              end if;
            when 5 =>
              tready_int                                            <= '1';
              if worker_tvalid_qual='1' then
                d_to_buffer.tdata(511 downto 416)                   <= i_worker_axis.tdata(95 downto 0); 
                cache_data(191 downto 0)                            <= i_worker_axis.tdata(287 downto 96);
                d_to_buffer.tstart                                  <= '0';
                start_flag                                          <= '0';
                schedule_tlast                                      <= i_worker_axis.tlast;
                tready_int                                          <= not i_worker_axis.tlast; -- if packing isn't continueing we still have to consume the stored word, give us a cycle to do so.
                d_to_buffer.tvalid                                  <= '1';
                packer_mux_state                                    := packer_mux_state + 1;
              end if;
            when 6 =>
              tready_int                                            <= '1';
              if schedule_tlast='1' then 
                -- we need to output the last word which happens regardless of if there's valid data (which there shouldn't be since tready='0')
                d_to_buffer.tdata                                   <= (others => '0');
                d_to_buffer.tdata(191 downto 0)                     <= cache_data(191 downto 0);
                d_to_buffer.tstart                                  <= '0';
                d_to_buffer.tlast                                   <= '1';
                d_to_buffer.tkeep(63 downto 24)                     <= (others => '0');
                start_flag                                          <= '1';
                packer_mux_state                                    := 0;
                schedule_tlast                                      <= '0';
                d_to_buffer.tvalid                                  <= '1';
              else -- we need to consume the cache data AND capture new data
                if worker_tvalid_qual='1' then
                  d_to_buffer.tdata                                 <= (others => '0');
                  d_to_buffer.tdata(191 downto 0)                   <= cache_data(191 downto 0);
                  d_to_buffer.tdata(479 downto 192)                 <= i_worker_axis.tdata;
                  d_to_buffer.tstart                                <= '0';
                  start_flag                                        <= '0';
                  d_to_buffer.tlast                                 <= i_worker_axis.tlast;
                  if i_worker_axis.tlast='1' then
                    start_flag                                      <= '1';
                    packer_mux_state                                := 0;
                    d_to_buffer.tkeep(63 downto 60)                 <=(others => '0');
                    d_to_buffer.tvalid                              <= '1';
                  else
                    packer_mux_state                                := packer_mux_state + 1;
                  end if;
                end if;          
              end if;
            when 7 =>
              tready_int                                            <= '1';
              if worker_tvalid_qual='1' then
                d_to_buffer.tdata(511 downto 480)                   <= i_worker_axis.tdata(31 downto 0); 
                cache_data(255 downto 0)                            <= i_worker_axis.tdata(287 downto 32);
                d_to_buffer.tstart                                  <= '0';
                start_flag                                          <= '0';
                schedule_tlast                                      <= i_worker_axis.tlast;
                tready_int                                          <= not i_worker_axis.tlast; -- if packing isn't continueing we still have to consume the stored word, give us a cycle to do so.
                d_to_buffer.tvalid                                  <= '1';
                packer_mux_state                                    := packer_mux_state + 1;
              end if;
            when 8 =>
              tready_int                                            <= '1';
              if schedule_tlast='1' then 
                -- we need to output the last word which happens regardless of if there's valid data (which there shouldn't be since tready='0')
                d_to_buffer.tdata                                   <= (others => '0');
                d_to_buffer.tdata(255 downto 0)                     <= cache_data(255 downto 0);
                d_to_buffer.tstart                                  <= '0';
                d_to_buffer.tlast                                   <= '1';
                d_to_buffer.tvalid                                  <= '1';
                d_to_buffer.tkeep(63 downto 32)                     <= (others => '0');
                start_flag                                          <= '1';
                packer_mux_state                                    := 0;
                schedule_tlast                                      <= '0';
              else -- we need to consume the cache data AND capture new data
                if worker_tvalid_qual='1' then
                  d_to_buffer.tdata                                 <= (others => '0');
                  d_to_buffer.tdata(255 downto 0)                   <= cache_data(255 downto 0);
                  d_to_buffer.tdata(511 downto 256)                 <= i_worker_axis.tdata(255 downto 0);
                  cache_data(31 downto 0)                           <= i_worker_axis.tdata(287 downto 256);
                  d_to_buffer.tstart                                <= '0';
                  start_flag                                        <= '0';
                  schedule_tlast                                    <= i_worker_axis.tlast;
                  tready_int                                        <= not i_worker_axis.tlast; -- if packing isn't continueing we still have to consume the stored word, give us a cycle to do so.
                  d_to_buffer.tvalid                                <= '1';
                  packer_mux_state                                  := packer_mux_state + 1;
                end if;          
              end if;
            when 9 =>
              tready_int                                            <= '1';
              if schedule_tlast='1' then 
                -- we need to output the last word which happens regardless of if there's valid data (which there shouldn't be since tready='0')
                d_to_buffer.tdata                                   <= (others => '0');
                d_to_buffer.tdata(31 downto 0)                      <= cache_data(31 downto 0);
                d_to_buffer.tstart                                  <= '0';
                d_to_buffer.tlast                                   <= '1';
                d_to_buffer.tvalid                                  <= '1';
                d_to_buffer.tkeep(63 downto 4)                      <= (others => '0');
                start_flag                                          <= '1';
                packer_mux_state                                    := 0;
                schedule_tlast                                      <= '0';
              else -- we need to consume the cache data AND capture new data
                if worker_tvalid_qual='1' then
                  d_to_buffer.tdata                                 <= (others => '0');
                  d_to_buffer.tdata(31 downto 0)                    <= cache_data(31 downto 0);
                  d_to_buffer.tdata(319 downto 32)                  <= i_worker_axis.tdata;
                  d_to_buffer.tstart                                <= '0';
                  start_flag                                        <= '0';
                  d_to_buffer.tlast                                 <= i_worker_axis.tlast;
                  if i_worker_axis.tlast='1' then
                    start_flag                                      <= '1';
                    packer_mux_state                                := 0;
                    d_to_buffer.tkeep(63 downto 40)                 <=(others => '0');
                    d_to_buffer.tvalid                              <= '1';
                  else
                    packer_mux_state                                := packer_mux_state + 1;
                  end if;
                end if;          
              end if;
            when 10 =>
              tready_int                                            <= '1';
              if worker_tvalid_qual='1' then
                d_to_buffer.tdata(511 downto 320)                   <= i_worker_axis.tdata(191 downto 0); 
                cache_data(95 downto 0)                             <= i_worker_axis.tdata(287 downto 192);
                d_to_buffer.tstart                                  <= '0';
                start_flag                                          <= '0';
                schedule_tlast                                      <= i_worker_axis.tlast;
                tready_int                                          <= not i_worker_axis.tlast; -- if packing isn't continueing we still have to consume the stored word, give us a cycle to do so.
                d_to_buffer.tvalid                                  <= '1';
                packer_mux_state                                    := packer_mux_state + 1;
              end if;
            when 11 =>
              tready_int                                            <= '1';
              if schedule_tlast='1' then 
                -- we need to output the last word which happens regardless of if there's valid data (which there shouldn't be since tready='0')
                d_to_buffer.tdata                                   <= (others => '0');
                d_to_buffer.tdata(95 downto 0)                      <= cache_data(95 downto 0);
                d_to_buffer.tstart                                  <= '0';
                d_to_buffer.tlast                                   <= '1';
                d_to_buffer.tkeep(63 downto 12)                     <= (others => '0');
                start_flag                                          <= '1';
                packer_mux_state                                    := 0;
                schedule_tlast                                      <= '0';
                d_to_buffer.tvalid                                  <= '1';
              else -- we need to consume the cache data AND capture new data
                if worker_tvalid_qual='1' then
                  d_to_buffer.tdata                                 <= (others => '0');
                  d_to_buffer.tdata(95 downto 0)                    <= cache_data(95 downto 0);
                  d_to_buffer.tdata(383 downto 96)                  <= i_worker_axis.tdata;
                  d_to_buffer.tstart                                <= '0';
                  start_flag                                        <= '0';
                  d_to_buffer.tlast                                 <= i_worker_axis.tlast;
                  if i_worker_axis.tlast='1' then
                    start_flag                                      <= '1';
                    packer_mux_state                                := 0;
                    d_to_buffer.tkeep(63 downto 48)                 <=(others => '0');
                    d_to_buffer.tvalid                              <= '1';
                  else
                    packer_mux_state                                := packer_mux_state + 1;
                  end if;
                end if;          
              end if;
            when 12 =>
              tready_int                                            <= '1';
              if worker_tvalid_qual='1' then
                d_to_buffer.tdata(511 downto 384)                   <= i_worker_axis.tdata(127 downto 0); 
                cache_data(159 downto 0)                            <= i_worker_axis.tdata(287 downto 128);
                d_to_buffer.tstart                                  <= '0';
                start_flag                                          <= '0';
                schedule_tlast                                      <= i_worker_axis.tlast;
                tready_int                                          <= not i_worker_axis.tlast; -- if packing isn't continueing we still have to consume the stored word, give us a cycle to do so.
                d_to_buffer.tvalid                                  <= '1';
                packer_mux_state                                    := packer_mux_state + 1;
              end if;
            when 13 =>
              tready_int                                            <= '1';
              if schedule_tlast='1' then 
                -- we need to output the last word which happens regardless of if there's valid data (which there shouldn't be since tready='0')
                d_to_buffer.tdata                                   <= (others => '0');
                d_to_buffer.tdata(159 downto 0)                     <= cache_data(159 downto 0);
                d_to_buffer.tstart                                  <= '0';
                d_to_buffer.tlast                                   <= '1';
                d_to_buffer.tkeep(63 downto 20)                     <= (others => '0');
                start_flag                                          <= '1';
                packer_mux_state                                    := 0;
                schedule_tlast                                      <= '0';
                d_to_buffer.tvalid                                  <= '1';
              else -- we need to consume the cache data AND capture new data
                if worker_tvalid_qual='1' then
                  d_to_buffer.tdata                                 <= (others => '0');
                  d_to_buffer.tdata(159 downto 0)                   <= cache_data(159 downto 0);
                  d_to_buffer.tdata(447 downto 160)                 <= i_worker_axis.tdata;
                  d_to_buffer.tstart                                <= '0';
                  start_flag                                        <= '0';
                  d_to_buffer.tlast                                 <= i_worker_axis.tlast;
                  if i_worker_axis.tlast='1' then
                    start_flag                                      <= '1';
                    packer_mux_state                                := 0;
                    d_to_buffer.tkeep(63 downto 56)                 <=(others => '0');
                    d_to_buffer.tvalid                              <= '1';
                  else
                    packer_mux_state                                := packer_mux_state + 1;
                  end if;
                end if;          
              end if;
            when 14 =>
              tready_int                                            <= '1';
              if worker_tvalid_qual='1' then
                d_to_buffer.tdata(511 downto 448)                   <= i_worker_axis.tdata(63 downto 0); 
                cache_data(223 downto 0)                            <= i_worker_axis.tdata(287 downto 64);
                d_to_buffer.tstart                                  <= '0';
                start_flag                                          <= '0';
                schedule_tlast                                      <= i_worker_axis.tlast;
                tready_int                                          <= not i_worker_axis.tlast; -- if packing isn't continueing we still have to consume the stored word, give us a cycle to do so.
                d_to_buffer.tvalid                                  <= '1';
                packer_mux_state                                    := packer_mux_state + 1;
              end if;
            when 15 =>
              tready_int                                            <= '1';
              if schedule_tlast='1' then
                -- we need to output the last word which happens regardless of if there's valid data (which there shouldn't be since tready='0')
                d_to_buffer.tdata                                   <= (others => '0');
                d_to_buffer.tdata(223 downto 0)                     <= cache_data(223 downto 0);
                d_to_buffer.tstart                                  <= '0';
                d_to_buffer.tlast                                   <= '1';
                d_to_buffer.tkeep(63 downto 28)                     <= (others => '0');
                start_flag                                          <= '1';
                packer_mux_state                                    := 0;
                d_to_buffer.tvalid                                  <= '1';
                schedule_tlast                                      <= '0';              
              else
                if worker_tvalid_qual='1' then
                  d_to_buffer.tdata(223 downto 0)                     <= cache_data(223 downto 0);
                  d_to_buffer.tdata(511 downto 224)                   <= i_worker_axis.tdata; 
                  d_to_buffer.tstart                                  <= '0';
                  start_flag                                          <= '0';
                  d_to_buffer.tlast                                   <= i_worker_axis.tlast;
                  d_to_buffer.tvalid                                  <= '1';
                  packer_mux_state                                    := 0;
                  if i_worker_axis.tlast='1' then
                    start_flag                                        <= '1';
                  end if;
                end if;
              end if;              
            end case;
          packer_mux_stateS             <= packer_mux_state;
          d_to_buffer_d1                                            <= d_to_buffer;
          if i_reset='1' then
            packer_mux_state            := 0;
            packer_mux_stateS           <= 0;
            start_flag                  <= '1';
            d_to_buffer.tvalid          <= '0';
            d_to_buffer_d1.tvalid       <= '0';
            tready_int                  <= '1';
          end if;
        end if;
      end process;
  
      out_buffer : entity siriushdl.axis_buffer_1_0
        generic map(
          g_data_buffsize           => c_outdatabuff_datasize,
          g_meta_buffsize           => 16,
          g_data_almost_full_thresh => c_outdatabuff_afullt,
          g_meta_almost_full_thresh => 8,
          g_axi_mode_input          => false,
          g_axi_mode_output         => True,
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
          i_w00_axis      => d_to_buffer_d1,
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
  
  
  
  
    end block in288out512_notkeep;
elsif (g_output_width_tdata mod 8)=0 and (g_input_width_tdata mod 8)=0 generate
mod8 : block
  signal start_flag           : std_logic;
  signal tdest_tempA          : std_logic_vector(i_worker_axis.tdest'length-1 downto 0);
  signal tid_tempA            : std_logic_vector(i_worker_axis.tid'length-1 downto 0);
  signal tuser_tempA          : std_logic_vector(i_worker_axis.tuser'length-1 downto 0);
  signal A_start_Valid        : std_logic;
  signal tdest_tempB          : std_logic_vector(i_worker_axis.tdest'length-1 downto 0);
  signal tid_tempB            : std_logic_vector(i_worker_axis.tid'length-1 downto 0);
  signal tuser_tempB          : std_logic_vector(i_worker_axis.tuser'length-1 downto 0);
  signal B_start_Valid        : std_logic;
  signal AB_ping_pongW        : std_logic; -- when '0' next to write is A, when '1' next to write is B.
  signal AB_ping_pongR        : std_logic; -- when '0' next to read is A, when '1' next to read is B.
  signal regdata_byte_enableS : std_logic_vector((c_reg_size/8)-1 downto 0);
  signal regdataS             : std_logic_vector(c_reg_size-1 downto 0); -- @suppress "Signal regdataS is never read"
  signal reglast_enableS      : std_logic_vector((c_reg_size/8)-1 downto 0); -- @suppress "Signal reglast_enableS is never read"
  signal regstart_enableS     : std_logic_vector((c_reg_size/8)-1 downto 0);  -- @suppress "Signal regstart_enableS is never read"
  begin
    tready <= '0' when (A_start_Valid='1' and B_start_Valid='1') else '1' when unsigned(regdata_byte_enableS(regdata_byte_enableS'length-1 downto regdata_byte_enableS'length-i_worker_axis.tkeep'length))=0 and buffer_axis_to_logic.tready='1' else '0';

    width_adpt_proc : process (i_clk)

    variable byte_to_write : integer range 0 to (c_reg_size/8);
    variable bytes_to_shift : integer range 0 to (c_reg_size/8);
    variable tlast_found    : boolean;
    variable do_shift       : boolean;
    variable regdata              : std_logic_vector(c_reg_size-1 downto 0);
    variable regdata_byte_enable  : std_logic_vector((c_reg_size/8)-1 downto 0);
    variable regstart_enable      : std_logic_vector((c_reg_size/8)-1 downto 0);
    variable reglast_enable       : std_logic_vector((c_reg_size/8)-1 downto 0);
    begin
      if rising_edge(i_clk) then
        d_to_buffer.tvalid                                              <= '0';
        d_to_buffer.tdata                                               <= (others => '0');
        d_to_buffer.tkeep                                               <= (others => '0');
        d_to_buffer.tstrb                                               <= (others => '1');
        d_to_buffer.tlast                                               <= '0';
        bytes_to_shift                                                  := 0;
        tlast_found                                                     := false;
        do_shift                                                        := false;

        for byteidx in 0 to c_out_tstrb_tkeep_length-1 loop
          if regdata_byte_enable(byteidx)='1' and tlast_found=false then
            bytes_to_shift                                              := bytes_to_shift +1;
            d_to_buffer.tdata(byteidx*8+7 downto byteidx*8)             <= regdata(byteidx*8+7 downto byteidx*8);
            d_to_buffer.tkeep(byteidx)                                  <= '1';
            if byteidx=c_out_tstrb_tkeep_length-1 then
              do_shift                                                  := true;
            end if;
          end if;
          if reglast_enable(byteidx)='1' then
            d_to_buffer.tlast                                           <= '1';
            tlast_found                                                 := true;
            do_shift                                                    := true;
          end if;
        end loop;
        if do_shift then
          d_to_buffer.tvalid                                            <= '1';
          d_to_buffer.tstart                                            <= '0';
          if regstart_enable(0)='1' then -- it's a start!
            d_to_buffer.tstart                                          <= '1';
            AB_ping_pongR                                               <= not AB_ping_pongR;
            if AB_ping_pongR='0' then
              d_to_buffer.tdest                                         <= tdest_tempA;
              d_to_buffer.tid                                           <= tid_tempA;
              d_to_buffer.tuser                                         <= tuser_tempA;
              A_start_Valid                                             <= '0';
            else
              d_to_buffer.tdest                                         <= tdest_tempB;
              d_to_buffer.tid                                           <= tid_tempB;
              d_to_buffer.tuser                                         <= tuser_tempB;
              B_start_Valid                                             <= '0';
            end if;
          end if;
          regdata                                                       := std_logic_vector(shift_right(unsigned(regdata),bytes_to_shift*8));
          regdata_byte_enable                                           := std_logic_vector(shift_right(unsigned(regdata_byte_enable),bytes_to_shift));
          reglast_enable                                                := std_logic_vector(shift_right(unsigned(reglast_enable),bytes_to_shift));
          regstart_enable                                               := std_logic_vector(shift_right(unsigned(regstart_enable),bytes_to_shift));
        end if;
        if worker_tvalid_qual='1' then -- new data to store!
          -- this assumes that there are not breaks in the "regdata_byte_enable
          -- eg a squence like 11110000110 would be bad.
          -- as this code could overwrite valid data in the regdata.
          -- But that shouldn't happen as this code will typically place data as close to the beginning of the queue as possible.
          -- and the read side strictly shifts "valid" data from the right side.
          byte_to_write                                                 := f_lowest_zero(regdata_byte_enable);
          if byte_to_write>(regdata_byte_enable'length-i_worker_axis.tkeep'length) then
            o_width_adapt_error                                         <= '1';
          end if;
          assert signed(i_worker_axis.tstrb)=-1 report "Tkeep must always be '1'" severity failure;
          if start_flag='1' then
            if AB_ping_pongW='0' then
              tdest_tempA                                               <= i_worker_axis.tdest;
              tid_tempA                                                 <= i_worker_axis.tid;
              tuser_tempA                                               <= i_worker_axis.tuser;
              A_start_Valid                                             <= '1';
              if A_start_Valid='1' then
                o_width_adapt_error                                     <= '1';
              end if;
            else
              tdest_tempB                                               <= i_worker_axis.tdest;
              tid_tempB                                                 <= i_worker_axis.tid;
              tuser_tempB                                               <= i_worker_axis.tuser;
              B_start_Valid                                             <= '1';
              if B_start_Valid='1' then
                o_width_adapt_error                                     <= '1';
              end if;
            end if;
            start_flag                                                  <= '0';
            AB_ping_pongW                                               <= not AB_ping_pongW;
          end if;      
          for tkeepidx in 0 to i_worker_axis.tkeep'length-1 loop
            if i_worker_axis.tkeep(tkeepidx)='1' or g_input_uses_tkeep=false then
              reglast_enable(byte_to_write)                             := '0';
              if i_worker_axis.tlast='1' then
                if tkeepidx<i_worker_axis.tkeep'length-1 then
                  if i_worker_axis.tkeep(tkeepidx+1)='0' and g_input_uses_tkeep then -- this is the last valid
                    reglast_enable(byte_to_write)                       := '1';
                    start_flag                                          <= '1';
                  end if;
                else
                  reglast_enable(byte_to_write)                         := '1';
                  start_flag                                            <= '1';
                end if;
              end if;
              if tkeepidx=0 and start_flag='1' then
                regstart_enable(byte_to_write)                          := '1';
              else
                regstart_enable(byte_to_write)                          := '0';
              end if;
              regdata(((byte_to_write)*8)+7 downto ((byte_to_write)*8)) := i_worker_axis.tdata(tkeepidx*8+7 downto tkeepidx*8);
              regdata_byte_enable(byte_to_write)                        := '1';
              byte_to_write                                             := byte_to_write + 1;
            end if;
          end loop;
      
        end if;

        regdata_byte_enableS                                            <= regdata_byte_enable;
        regdataS                                                        <= regdata;
        reglast_enableS                                                 <= reglast_enable;
        regstart_enableS                                                <= regstart_enable;
        d_to_buffer_d1                                                  <= d_to_buffer;
        if i_reset='1' then
          o_width_adapt_error                                           <= '0';
          regdata_byte_enable                                           := (others => '0');
          d_to_buffer.tvalid                                            <= '0';
          d_to_buffer_d1.tvalid                                         <= '0';
          start_flag                                                    <= '1';
          A_start_Valid                                                 <= '0';
          B_start_Valid                                                 <= '0';
          AB_ping_pongW                                                 <= '0';
          AB_ping_pongR                                                 <= '0';
        end if;
      end if;
    end process width_adpt_proc;

    out_buffer : entity siriushdl.axis_buffer_1_0
      generic map(
        g_data_buffsize           => c_outdatabuff_datasize,
        g_meta_buffsize           => 16,
        g_data_almost_full_thresh => c_outdatabuff_afullt,
        g_meta_almost_full_thresh => 8,
        g_axi_mode_input          => false,
        g_axi_mode_output         => True,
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
        i_w00_axis      => d_to_buffer_d1,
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

end block mod8;
elsif (g_output_width_tdata mod 4)=0 and (g_input_width_tdata mod 4)=0 generate
mod4 : block
  signal start_flag           : std_logic;
  signal tdest_tempA          : std_logic_vector(i_worker_axis.tdest'length-1 downto 0);
  signal tid_tempA            : std_logic_vector(i_worker_axis.tid'length-1 downto 0);
  signal tuser_tempA          : std_logic_vector(i_worker_axis.tuser'length-1 downto 0);
  signal A_start_Valid        : std_logic;
  signal tdest_tempB          : std_logic_vector(i_worker_axis.tdest'length-1 downto 0);
  signal tid_tempB            : std_logic_vector(i_worker_axis.tid'length-1 downto 0);
  signal tuser_tempB          : std_logic_vector(i_worker_axis.tuser'length-1 downto 0);
  signal B_start_Valid        : std_logic;
  signal AB_ping_pongW        : std_logic; -- when '0' next to write is A, when '1' next to write is B.
  signal AB_ping_pongR        : std_logic; -- when '0' next to read is A, when '1' next to read is B.
  signal regdata_nib_enableS  : std_logic_vector((c_reg_size/4)-1 downto 0);
  signal regdataS             : std_logic_vector(c_reg_size-1 downto 0); -- @suppress "signal regdataS is never read" -- @suppress "Signal regdataS is never read"
  signal reglast_enableS      : std_logic_vector((c_reg_size/4)-1 downto 0); -- @suppress "signal reglast_enableS is never read" -- @suppress "Signal reglast_enableS is never read"
  signal regstart_enableS     : std_logic_vector((c_reg_size/4)-1 downto 0); -- @suppress "signal regstart_enableS is never read" -- @suppress "Signal regstart_enableS is never read"
  begin
    tready <= '0' when (A_start_Valid='1' and B_start_Valid='1') else '1' when unsigned(regdata_nib_enableS(regdata_nib_enableS'length-1 downto regdata_nib_enableS'length-i_worker_axis.tdata'length/4))=0 and buffer_axis_to_logic.tready='1' else '0';

    width_adpt_proc : process (i_clk)

    variable nibble_to_write : integer range 0 to (c_reg_size/4);
    variable nibbles_to_shift : integer range 0 to (c_reg_size/4);
    variable tlast_found    : boolean;
    variable do_shift       : boolean;
    variable regdata              : std_logic_vector(c_reg_size-1 downto 0);
    variable regdata_nib_enable  : std_logic_vector((c_reg_size/4)-1 downto 0);
    variable regstart_enable      : std_logic_vector((c_reg_size/4)-1 downto 0);
    variable reglast_enable       : std_logic_vector((c_reg_size/4)-1 downto 0);
    begin
      if rising_edge(i_clk) then
        d_to_buffer.tvalid                                              <= '0';
        d_to_buffer.tdata                                               <= (others => '0');
        d_to_buffer.tkeep                                               <= (others => '0');
        d_to_buffer.tstrb                                               <= (others => '1');
        d_to_buffer.tlast                                               <= '0';
        nibbles_to_shift                                                := 0;
        tlast_found                                                     := false;
        do_shift                                                        := false;

        for nibbleidx in 0 to (d_to_buffer.tdata'length/4)-1 loop
          if regdata_nib_enable(nibbleidx)='1' and tlast_found=false then
            nibbles_to_shift                                            := nibbles_to_shift +1;
            d_to_buffer.tdata(nibbleidx*4+3 downto nibbleidx*4)         <= regdata(nibbleidx*4+3 downto nibbleidx*4);
            d_to_buffer.tkeep(nibbleidx/2)                              <= '1';
            if nibbleidx=((2*c_out_tstrb_tkeep_length)-1) then
              do_shift                                                  := true;
            end if;
          end if;
          if reglast_enable(nibbleidx)='1' then
            d_to_buffer.tlast                                           <= '1';
            tlast_found                                                 := true;
            do_shift                                                    := true;
          end if;
        end loop;
        if do_shift then
          d_to_buffer.tvalid                                            <= '1';
          d_to_buffer.tstart                                            <= '0';
          if regstart_enable(0)='1' then -- it's a start!
            d_to_buffer.tstart                                          <= '1';
            AB_ping_pongR                                               <= not AB_ping_pongR;
            if AB_ping_pongR='0' then
              d_to_buffer.tdest                                         <= tdest_tempA;
              d_to_buffer.tid                                           <= tid_tempA;
              d_to_buffer.tuser                                         <= tuser_tempA;
              A_start_Valid                                             <= '0';
            else
              d_to_buffer.tdest                                         <= tdest_tempB;
              d_to_buffer.tid                                           <= tid_tempB;
              d_to_buffer.tuser                                         <= tuser_tempB;
              B_start_Valid                                             <= '0';
            end if;
          end if;
          regdata                                                       := std_logic_vector(shift_right(unsigned(regdata),nibbles_to_shift*4));
          regdata_nib_enable                                            := std_logic_vector(shift_right(unsigned(regdata_nib_enable),nibbles_to_shift));
          reglast_enable                                                := std_logic_vector(shift_right(unsigned(reglast_enable),nibbles_to_shift));
          regstart_enable                                               := std_logic_vector(shift_right(unsigned(regstart_enable),nibbles_to_shift));
        end if;
        if worker_tvalid_qual='1' then -- new data to store!
          -- this assumes that there are not breaks in the "regdata_byte_enable
          -- eg a squence like 11110000110 would be bad.
          -- as this code could overwrite valid data in the regdata.
          -- But that shouldn't happen as this code will typically place data as close to the beginning of the queue as possible.
          -- and the read side strictly shifts "valid" data from the right side.
          nibble_to_write                                               := f_lowest_zero(regdata_nib_enable);
          if nibble_to_write>(regdata_nib_enable'length-(i_worker_axis.tdata'length/4)) then
            o_width_adapt_error                                         <= '1';
          end if;
          assert signed(i_worker_axis.tstrb)=-1 report "Tkeep must always be '1'" severity failure;
          if start_flag='1' then
            if AB_ping_pongW='0' then
              tdest_tempA                                               <= i_worker_axis.tdest;
              tid_tempA                                                 <= i_worker_axis.tid;
              tuser_tempA                                               <= i_worker_axis.tuser;
              A_start_Valid                                             <= '1';
              if A_start_Valid='1' then
                o_width_adapt_error                                     <= '1';
              end if;
            else
              tdest_tempB                                               <= i_worker_axis.tdest;
              tid_tempB                                                 <= i_worker_axis.tid;
              tuser_tempB                                               <= i_worker_axis.tuser;
              B_start_Valid                                             <= '1';
              if B_start_Valid='1' then
                o_width_adapt_error                                     <= '1';
              end if;
            end if;
            start_flag                                                  <= '0';
            AB_ping_pongW                                               <= not AB_ping_pongW;
          end if;      
          for tkeepidx in 0 to (i_worker_axis.tdata'length/4)-1 loop
            if i_worker_axis.tkeep(tkeepidx/2)='1' or g_input_uses_tkeep=false then
              reglast_enable(nibble_to_write)                           := '0';
              if i_worker_axis.tlast='1' then
                if tkeepidx<((i_worker_axis.tdata'length/4)-1) then
                  if (tkeepidx mod 2)=1 and i_worker_axis.tkeep((tkeepidx+1)/2)='0' then -- this is the last valid
                    reglast_enable(nibble_to_write)                     := '1';
                    start_flag                                          <= '1';
                  end if;
                else
                  reglast_enable(nibble_to_write)                       := '1';
                  start_flag                                            <= '1';
                end if;
              end if;
              if tkeepidx=0 and start_flag='1' then
                regstart_enable(nibble_to_write)                        := '1';
              else
                regstart_enable(nibble_to_write)                        := '0';
              end if;
              regdata(((nibble_to_write)*4)+3 downto ((nibble_to_write)*4)) := i_worker_axis.tdata(tkeepidx*4+3 downto tkeepidx*4);
              regdata_nib_enable(nibble_to_write)                       := '1';
              nibble_to_write                                           := nibble_to_write + 1;
            end if;
          end loop;
      
        end if;

        regdata_nib_enableS                                             <= regdata_nib_enable;
        regdataS                                                        <= regdata;
        reglast_enableS                                                 <= reglast_enable;
        regstart_enableS                                                <= regstart_enable;
        d_to_buffer_d1                                                  <= d_to_buffer;
        if i_reset='1' then
          o_width_adapt_error                                           <= '0';
          regdata_nib_enable                                            := (others => '0');
          d_to_buffer.tvalid                                            <= '0';
          d_to_buffer_d1.tvalid                                         <= '0';
          start_flag                                                    <= '1';
          A_start_Valid                                                 <= '0';
          B_start_Valid                                                 <= '0';
          AB_ping_pongW                                                 <= '0';
          AB_ping_pongR                                                 <= '0';
        end if;
      end if;
    end process width_adpt_proc;

    out_buffer : entity siriushdl.axis_buffer_1_0
      generic map(
        g_data_buffsize           => c_outdatabuff_datasize,
        g_meta_buffsize           => 16,
        g_data_almost_full_thresh => c_outdatabuff_afullt,
        g_meta_almost_full_thresh => 8,
        g_axi_mode_input          => false,
        g_axi_mode_output         => True,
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
        i_w00_axis      => d_to_buffer_d1,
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

end block mod4;
else generate -- use bit mode which will always work but is huge and slow.
mod1 : block
  -- in bit mode we make no attempt to use tkeep on the input, all bits are valid.
  signal start_flag           : std_logic;
  signal tdest_tempA          : std_logic_vector(i_worker_axis.tdest'length-1 downto 0);
  signal tid_tempA            : std_logic_vector(i_worker_axis.tid'length-1 downto 0);
  signal tuser_tempA          : std_logic_vector(i_worker_axis.tuser'length-1 downto 0);
  signal A_start_Valid        : std_logic;
  signal tdest_tempB          : std_logic_vector(i_worker_axis.tdest'length-1 downto 0);
  signal tid_tempB            : std_logic_vector(i_worker_axis.tid'length-1 downto 0);
  signal tuser_tempB          : std_logic_vector(i_worker_axis.tuser'length-1 downto 0);
  signal B_start_Valid        : std_logic;
  signal AB_ping_pongW        : std_logic; -- when '0' next to write is A, when '1' next to write is B.
  signal AB_ping_pongR        : std_logic; -- when '0' next to read is A, when '1' next to read is B.
  signal regdata_enableS      : std_logic_vector(c_reg_size-1 downto 0);

  begin
    tready <= '0' when (A_start_Valid='1' and B_start_Valid='1') else '1' when unsigned(regdata_enableS(regdata_enableS'length-1 downto regdata_enableS'length-i_worker_axis.tdata'length))=0 and buffer_axis_to_logic.tready='1' else '0';

    width_adpt_proc : process (i_clk)

    variable bits_to_write : integer range 0 to (c_reg_size);
    variable bits_to_shift : integer range 0 to (c_reg_size);
    variable tlast_found    : boolean;
    variable do_shift       : boolean;
    variable regdata              : std_logic_vector(c_reg_size-1 downto 0);
    variable regdata_enable       : std_logic_vector(c_reg_size-1 downto 0);
    variable regstart_enable      : std_logic_vector(c_reg_size-1 downto 0);
    variable reglast_enable       : std_logic_vector(c_reg_size-1 downto 0);
    begin
      if rising_edge(i_clk) then
        d_to_buffer.tvalid                                              <= '0';
        d_to_buffer.tdata                                               <= (others => '0');
        d_to_buffer.tkeep                                               <= (others => '0');
        d_to_buffer.tstrb                                               <= (others => '1');
        d_to_buffer.tlast                                               <= '0';
        bits_to_shift                                                   := 0;
        tlast_found                                                     := false;
        do_shift                                                        := false;

        for bitidx in 0 to g_output_width_tdata-1 loop
          if regdata_enable(bitidx)='1' and tlast_found=false then
            bits_to_shift                                               := bits_to_shift +1;
            d_to_buffer.tdata(bitidx)                                   <= regdata(bitidx);
            d_to_buffer.tkeep(bitidx/8)                                 <= '1';
            if bitidx=g_output_width_tdata-1 then
              do_shift                                                  := true;
            end if;
          end if;
          if reglast_enable(bitidx)='1' then
            d_to_buffer.tlast                                           <= '1';
            tlast_found                                                 := true;
            do_shift                                                    := true;
          end if;
        end loop;
        if do_shift then
          d_to_buffer.tvalid                                            <= '1';
          d_to_buffer.tstart                                            <= '0';
          if regstart_enable(0)='1' then -- it's a start!
            d_to_buffer.tstart                                          <= '1';
            AB_ping_pongR                                               <= not AB_ping_pongR;
            if AB_ping_pongR='0' then
              d_to_buffer.tdest                                         <= tdest_tempA;
              d_to_buffer.tid                                           <= tid_tempA;
              d_to_buffer.tuser                                         <= tuser_tempA;
              A_start_Valid                                             <= '0';
            else
              d_to_buffer.tdest                                         <= tdest_tempB;
              d_to_buffer.tid                                           <= tid_tempB;
              d_to_buffer.tuser                                         <= tuser_tempB;
              B_start_Valid                                             <= '0';
            end if;
          end if;
          regdata                                                       := std_logic_vector(shift_right(unsigned(regdata),bits_to_shift));
          regdata_enable                                                := std_logic_vector(shift_right(unsigned(regdata_enable),bits_to_shift));
          reglast_enable                                                := std_logic_vector(shift_right(unsigned(reglast_enable),bits_to_shift));
          regstart_enable                                               := std_logic_vector(shift_right(unsigned(regstart_enable),bits_to_shift));
        end if;
        if worker_tvalid_qual='1' then -- new data to store!
          -- this assumes that there are not breaks in the "regdata_byte_enable
          -- eg a squence like 11110000110 would be bad.
          -- as this code could overwrite valid data in the regdata.
          -- But that shouldn't happen as this code will typically place data as close to the beginning of the queue as possible.
          -- and the read side strictly shifts "valid" data from the right side.
          bits_to_write                                                 := f_lowest_zero(regdata_enable);
          if bits_to_write>(regdata_enable'length-i_worker_axis.tdata'length) then
            o_width_adapt_error                                         <= '1';
          end if;
          if start_flag='1' then
            if AB_ping_pongW='0' then
              tdest_tempA                                               <= i_worker_axis.tdest;
              tid_tempA                                                 <= i_worker_axis.tid;
              tuser_tempA                                               <= i_worker_axis.tuser;
              A_start_Valid                                             <= '1';
              if A_start_Valid='1' then
                o_width_adapt_error                                     <= '1';
              end if;
            else
              tdest_tempB                                               <= i_worker_axis.tdest;
              tid_tempB                                                 <= i_worker_axis.tid;
              tuser_tempB                                               <= i_worker_axis.tuser;
              B_start_Valid                                             <= '1';
              if B_start_Valid='1' then
                o_width_adapt_error                                     <= '1';
              end if;
            end if;
            start_flag                                                  <= '0';
            AB_ping_pongW                                               <= not AB_ping_pongW;
          end if;
          assert signed(i_worker_axis.tkeep)=-1 report "Tkeep must always be '1'" severity failure;
          assert signed(i_worker_axis.tstrb)=-1 report "tstrb must always be '1'" severity failure;
          regdata(bits_to_write+i_worker_axis.tdata'length-1 downto bits_to_write) := i_worker_axis.tdata;
          reglast_enable(bits_to_write+i_worker_axis.tdata'length-2 downto bits_to_write) := (others => '0');
          reglast_enable(bits_to_write+i_worker_axis.tdata'length-1) := i_worker_axis.tlast;
          if i_worker_axis.tlast='1' then
            start_flag    <= '1';
          end if;
          regstart_enable(bits_to_write+i_worker_axis.tdata'length-1 downto bits_to_write+1) := (others => '0');
          regstart_enable(bits_to_write) := start_flag;
          regdata_enable(bits_to_write+i_worker_axis.tdata'length-1 downto bits_to_write) := (others => '1');    
        end if;
        regdata_enableS                                                 <= regdata_enable;
        d_to_buffer_d1                                                  <= d_to_buffer;
        if i_reset='1' then
          o_width_adapt_error                                           <= '0';
          regdata_enable                                                := (others => '0');
          d_to_buffer.tvalid                                            <= '0';
          d_to_buffer_d1.tvalid                                         <= '0';
          start_flag                                                    <= '1';
          A_start_Valid                                                 <= '0';
          B_start_Valid                                                 <= '0';
          AB_ping_pongW                                                 <= '0';
          AB_ping_pongR                                                 <= '0';
        end if;
      end if;
    end process width_adpt_proc;

    out_buffer : entity siriushdl.axis_buffer_1_0
      generic map(
        g_data_buffsize           => c_outdatabuff_datasize,
        g_meta_buffsize           => 16,
        g_data_almost_full_thresh => c_outdatabuff_afullt,
        g_meta_almost_full_thresh => 8,
        g_axi_mode_input          => false,
        g_axi_mode_output         => True,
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
        i_w00_axis      => d_to_buffer_d1,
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
  end block mod1;
end generate width_mode_generate; 




      

      

                


      
end architecture axis_width_adapter_1_0_arch;
