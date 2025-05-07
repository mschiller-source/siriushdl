--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  tb_axis_width_adapter_1_0
-- Created by: Matthew Schiller
-- Created on: September 27, 2023
-- Description: Test bench to try multiple width inputs and outputs.

--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

library vunit_lib; 
context vunit_lib.vunit_context;

library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;
use ieee.math_real.all;

library osvvm;
use osvvm.RandomPkg.all;

entity tb_axis_width_adapter_1_0 is
   generic (
    g_input_width_tdata       : natural;  -- NOTE TSTRB, are NOT supported by this block and are not handled, output TSTRB will be '1' and input TSTRB will be ignored.   A wrapper for this block or a derivative could be made to support those signals
                                                -- Because this block can support non-standard sizes (eg 18 bits), the block will round up TSTRB/TKEEP to next higher multiple of 8
                                                -- we will never use TSTRB (always set to '1') on output, and ignored on input.  But output Tkeep will be set based on used bits.
                                                
    g_output_width_tdata      : natural;
    g_random_packets_to_generate : integer := 50;
    g_min_packet_length       : natural := 1;
    g_max_packet_length       : natural := 1024;
    g_max_random_enable_wait  : natural := 8;
    g_max_random_tready_wait  : natural := 8;
    runner_cfg                : string := runner_cfg_default);
end entity tb_axis_width_adapter_1_0;

architecture tb_axis_width_adapter_1_0_arch of tb_axis_width_adapter_1_0 is
signal clk                              : std_logic := '0';
signal reset                            : std_logic := '1';
signal test_done                        : std_logic := '0';
constant c_ratio                        : integer := (g_input_width_tdata/g_output_width_tdata); -- when this ratio is high we need to change threshold to get extra time.
constant c_min_packet_length            : integer := maximum(c_ratio,g_min_packet_length); -- We never test packets smaller than the ratio in random mode.

constant c_in_data_length               : integer := g_input_width_tdata;
constant c_in_tstrb_tkeep_length        : integer := integer(ceil(real(c_in_data_length)/8.0)); -- this might not be correct if c_data_length isn't a multiple of 8... think before changing c_data_length....
constant c_in_tuser_length              : integer := 16;
constant c_in_tid_length                : integer := 4;
constant c_in_tdest_length              : integer := 8;

constant c_out_data_length              : integer := g_output_width_tdata;
constant c_out_tstrb_tkeep_length       : integer := integer(ceil(real(c_out_data_length)/8.0)); -- this might not be correct if c_data_length isn't a multiple of 8... think before changing c_data_length....
constant c_out_tuser_length             : integer := c_in_tuser_length;
constant c_out_tid_length               : integer := c_in_tid_length;
constant c_out_tdest_length             : integer := c_in_tdest_length;


signal axis_to_width_adapter_in         : t_axi_s_c_to_w(tdata(c_in_data_length-1 downto 0),tstrb(c_in_tstrb_tkeep_length-1 downto 0),tkeep(c_in_tstrb_tkeep_length-1 downto 0),tid(c_in_tid_length-1 downto 0),tuser(c_in_tuser_length-1 downto 0),tdest(c_in_tdest_length-1 downto 0));
signal axis_to_width_adapter_out        : t_axi_s_w_to_c;
signal axis_from_width_adapter_out      : t_axi_s_c_to_w(tdata(c_out_data_length-1 downto 0),tstrb(c_out_tstrb_tkeep_length-1 downto 0),tkeep(c_out_tstrb_tkeep_length-1 downto 0),tid(c_out_tid_length-1 downto 0),tuser(c_out_tuser_length-1 downto 0),tdest(c_out_tdest_length-1 downto 0));
signal axis_from_width_adapter_in       : t_axi_s_w_to_c;
signal error                            : unsigned(3 downto 0);


procedure gen_counting_data_axis (signal clk : in std_logic; signal axis_out : out t_axi_s_c_to_w; signal axis_in : in t_axi_s_w_to_c; variable input_count : integer; constant use_rand_enable : boolean; variable rnd: inout RandomPType) is
  variable bit_width_of_counter : integer;
  variable cur_data_count       : integer;
  variable cur_data_bit         : integer;
  variable temp_data            : std_logic_vector(minimum(g_input_width_tdata,g_output_width_tdata)-1 downto 0);
  variable temp_data_bits_left  : integer;
  variable tempint              : integer;
  variable tempslv              : std_logic_vector(g_max_random_enable_wait-1 downto 0);
  begin
    --report "Sending Message length=" & integer'image(input_count) severity note;
    bit_width_of_counter        := minimum(g_input_width_tdata,g_output_width_tdata);
    cur_data_count              := 1;
    cur_data_bit                := 0;
    temp_data_bits_left         := 0;
    wait until clk'event and clk='1';
    -- we need to generate a counting pattern that accounts for the smallest bit width
    -- if g_input_width_tdata<g_output_width_tdata then we want counting patterns based on g_input_width otherwise g_output_width
    for d_idx in 1 to input_count loop
      --report "d_idx = " & integer'image(d_idx) severity note;
      temp_data := std_logic_vector(to_signed(cur_data_count,bit_width_of_counter));
      cur_data_bit := 0;
      --report "ttemplefta temp_data_bits_left=" & integer'image(temp_data_bits_left) & "tempdata=0x" & to_hstring(temp_data) severity note;
      if temp_data_bits_left>0 then
        -- we need to consume a data word from the last run around the loop
        tempint := minimum(temp_data_bits_left,g_output_width_tdata-cur_data_bit); -- we'll consume as much as we can of this word
        --report "ttempleftb tempint=" & integer'image(tempint) severity note;
        axis_out.tdata(cur_data_bit+tempint-1 downto cur_data_bit) <= temp_data(temp_data'length-1 downto temp_data'length-tempint);
        --report "partial start word cur_data_count = " & integer'image(cur_data_count) & " temp_Data_bits_left=" & integer'image(temp_data_bits_left) severity note;
        temp_data_bits_left := temp_data_bits_left - tempint;
        cur_data_bit := cur_data_bit + tempint;
        --report "ttempleftc tempint=" & integer'image(tempint) & "temp_Data_bits_left=" & integer'image(temp_data_bits_left) & "cur_data_bit=" & integer'image(cur_data_bit) severity note;
        if temp_data_bits_left=0 then
          if cur_data_count >=0 then
            cur_data_count := (-1 * (cur_data_count+1)); -- flip it negative
          else
            cur_data_count := (-1 * (cur_data_count-1)); -- flip it positive again and bigger by 1.
          end if;
          temp_data := std_logic_vector(to_signed(cur_data_count,bit_width_of_counter));   
          --report "ttempleftd tempdata=0x" & to_hstring(temp_data);
        end if;
      end if;

      if temp_data_bits_left=0 then
          -- attempt to consume whole words.

        --report "cur_data_count = " & integer'image(cur_data_count) severity note;
        while cur_data_bit<=(g_input_width_tdata-bit_width_of_counter) loop
          -- fill tdata with a counting pattern up until we run out of data
          temp_data := std_logic_vector(to_signed(cur_data_count,bit_width_of_counter));
          axis_out.tdata(cur_data_bit+bit_width_of_counter-1 downto cur_data_bit) <= temp_data;
          --report "cur_data_count = " & integer'image(cur_data_count) & " cur_data_bit =" & integer'image(cur_data_bit) & " bit_width_of_counter=" & integer'image(bit_width_of_counter) severity note;
          cur_data_bit := cur_data_bit + bit_width_of_counter;
          if cur_data_count >=0 then
            cur_data_count := (-1 * (cur_data_count+1)); -- flip it negative
          else
            cur_data_count := (-1 * (cur_data_count-1)); -- flip it positive again and bigger by 1.
          end if;
          
          temp_data := std_logic_vector(to_signed(cur_data_count,bit_width_of_counter));   
        end loop;
      end if;

      -- fill the current input with a partial if applicable.
      temp_data := std_logic_vector(to_signed(cur_data_count,bit_width_of_counter));
      --report "tprefill: temp_data_bits_left=" & integer'image(temp_data_bits_left) & "cur_data_bit=" & integer'image(cur_data_bit) & " g_input_width_tdata=" & integer'image(g_input_width_tdata) severity note;
      if cur_data_bit<g_input_width_tdata and temp_data_bits_left=0 then
        -- we need a partial word to full up tdata
        --report "filling word cur_data_bit=" & integer'image(cur_data_bit) & " temp_Data_bits_left=" & integer'image(temp_data_bits_left);
        axis_out.tdata(g_input_width_tdata-1 downto cur_data_bit) <= temp_data((g_input_width_tdata-cur_data_bit)-1 downto 0);
        -- we haven't used all of this temp data so set a variable so we know how much is left
        temp_data_bits_left := temp_data'length-(g_input_width_tdata-cur_data_bit);
      end if;
      --report "tpostfill: temp_data_bits_left=" & integer'image(temp_data_bits_left) & "cur_data_bit=" & integer'image(cur_data_bit) & " g_input_width_tdata=" & integer'image(g_input_width_tdata) severity note;

      -- at this point the data word should be full... So output the data
      axis_out.tvalid <= '1';
      axis_out.tstrb  <= std_logic_vector(to_signed(-1,axis_out.tstrb'length));
      axis_out.tkeep  <= std_logic_vector(to_signed(-1,axis_out.tkeep'length));
      if d_idx=input_count then
        axis_out.tlast <= '1';
      else
        axis_out.tlast <= '0';
      end if;
      if d_idx=1 then
        axis_out.tuser  <= std_logic_vector(to_unsigned(input_count,axis_out.tuser'length));
        axis_out.tdest  <= std_logic_vector(to_unsigned(input_count mod (2**axis_out.tdest'length),axis_out.tdest'length));
        axis_out.tid    <= std_logic_vector(to_unsigned(input_count mod (2**axis_out.tid'length),axis_out.tid'length));
      end if;
      wait until clk'event and clk='1' and axis_in.tready='1';
      axis_out.tvalid <= '0';
      --report "just sent 0x" & to_hstring(axis_out.tdata) severity note;
      if use_rand_enable then
        tempslv := rnd.RandSlv(tempslv'length);
        for idx in 0 to tempslv'length-1 loop
          if tempslv(idx)='1' then
            wait until clk'event and clk='1';
          end if;
        end loop;
      end if;
    end loop;
  end procedure gen_counting_data_axis;
      

signal data_words_received  : integer := 0;
signal packets_received     : integer := 0;

begin
  clkA_gen : process
  begin
    clk <= '0';
    wait for 5 nS;
    clk <= '1';
    wait for 5 nS;
    if test_done='1' then
      wait;
    end if;
  end process clkA_gen;

  main_proc : process
  --variable rnd              : RandomPType;
  variable packet_len       : integer; 
  variable expected_packets : integer;
  variable expected_data    : integer;
  variable temp_int         : integer;
  variable rnd              : RandomPType;
  begin
    while test_suite loop
      test_done                 <= '0';
      test_runner_setup(runner, runner_cfg);
      rnd.InitSeed(rnd'instance_name);
      reset                     <= '1';
      axis_to_width_adapter_in.tdata  <= (others => '0');
      axis_to_width_adapter_in.tdest  <= (others => '0');
      axis_to_width_adapter_in.tuser  <= (others => '0');
      axis_to_width_adapter_in.tid    <= (others => '0');
      axis_to_width_adapter_in.tstrb  <= (others => '0');
      axis_to_width_adapter_in.tkeep  <= (others => '0');
      axis_to_width_adapter_in.tvalid <= '0';
      axis_to_width_adapter_in.tlast  <= '0';
      axis_to_width_adapter_in.tstart <= 'U';
      wait for 100 ns;
      wait until clk'event and clk='1';
      reset                     <= '0';
      wait until clk'event and clk='1';
      expected_data             := 0;
      if run("constant_enable_nowait_4packets") then
        packet_len := 16;
        expected_packets := 4;
        temp_int := packet_len*g_input_width_tdata; -- total number of bits; 
        expected_data := expected_data + integer(ceil(real(temp_int)/real(g_output_width_tdata)));
        --report "plen=" & integer'image(packet_len) & " temp_int=" & integer'image(temp_int) & " Expected Data=" & integer'image(expected_data) severity note;
        gen_counting_data_axis(clk,axis_to_width_adapter_in,axis_to_width_adapter_out, packet_len, false,rnd);
        packet_len := 32; 
        temp_int := packet_len*g_input_width_tdata; -- total number of bits; 
        expected_data := expected_data + integer(ceil(real(temp_int)/real(g_output_width_tdata)));
        --report "plen=" & integer'image(packet_len) & " temp_int=" & integer'image(temp_int) & " Expected Data=" & integer'image(expected_data) severity note;
        gen_counting_data_axis(clk,axis_to_width_adapter_in,axis_to_width_adapter_out, packet_len, false,rnd);
        if g_input_width_tdata=480 and g_output_width_tdata=192 then
          -- we only test even lengths for this width combo
          packet_len := 6;
        else
          packet_len := 7;
        end if;
        temp_int := packet_len*g_input_width_tdata; -- total number of bits; 
        expected_data := expected_data + integer(ceil(real(temp_int)/real(g_output_width_tdata)));
        --report "plen=" & integer'image(packet_len) & " temp_int=" & integer'image(temp_int) & " Expected Data=" & integer'image(expected_data) severity note;
        gen_counting_data_axis(clk,axis_to_width_adapter_in,axis_to_width_adapter_out, packet_len, false,rnd);
        if g_input_width_tdata=480 and g_output_width_tdata=192 then
          -- we only test even lengths for this width combo
          packet_len := 10;
        else
          packet_len := 9;
        end if;
        temp_int := packet_len*g_input_width_tdata; -- total number of bits; 
        expected_data := expected_data + integer(ceil(real(temp_int)/real(g_output_width_tdata)));
        --report "plen=" & integer'image(packet_len) & " temp_int=" & integer'image(temp_int) & " Expected Data=" & integer'image(expected_data) severity note;
        gen_counting_data_axis(clk,axis_to_width_adapter_in,axis_to_width_adapter_out, packet_len, false,rnd);
        wait for 2 us;
        
        check(packets_received=expected_packets,"Did not received all expected packets expected: " & integer'image(expected_packets) & " received: " & integer'image(packets_received));
        check(data_words_received=expected_data,"Did not receive all expected data words expected: " & integer'image(expected_data) & " received: " & integer'image(data_words_received));
      elsif run("random_wait_random_enable_random_packet_length") then
        for pckidx in 1 to g_random_packets_to_generate loop
          packet_len :=  rnd.RandInt(c_min_packet_length, g_max_packet_length);
          if g_input_width_tdata=480 and g_output_width_tdata=192 then
            -- force packet_len to be even
            packet_len := packet_len + (packet_len mod 2);
          end if;
          temp_int := packet_len*g_input_width_tdata; -- total number of bits; 
          expected_data := expected_data + integer(ceil(real(temp_int)/real(g_output_width_tdata)));
          --report "Generating Random Packet #" & integer'image(pckidx) & " plen=" & integer'image(packet_len) & " temp_int=" & integer'image(temp_int) & " Expected Data=" & integer'image(expected_data) severity note;
          gen_counting_data_axis(clk,axis_to_width_adapter_in,axis_to_width_adapter_out, packet_len, true,rnd);
        end loop;
        wait for 2 us;
      end if;
    end loop;
    test_done <= '1';
    test_runner_cleanup(runner); -- Simulation ends here
    wait;
  end process main_proc;
  
  data_check : process(clk)
  variable input_packet_length    : integer;
  variable cur_data_count         : integer;
  constant c_bit_width_of_counter : integer := minimum(g_input_width_tdata,g_output_width_tdata);
  variable next_bit_of_odata      : integer := g_output_width_tdata;
  variable next_bit_of_cdata      : integer := c_bit_width_of_counter;
  variable odata_check            : std_logic_vector(g_output_width_tdata-1 downto 0);
  variable temp_data              : std_logic_vector(c_bit_width_of_counter-1 downto 0);
  variable bits_to_use            : integer;
  variable output_packet_length   : integer;
  variable pkt_data_words         : integer;
  variable tkeep_check            : std_logic_vector(c_out_tstrb_tkeep_length-1 downto 0);
  variable tbits_checked          : integer;
  variable tbits_expected         : integer;
  variable tdest_check            : std_logic_vector(c_out_tdest_length-1 downto 0);
  variable tid_check              : std_logic_vector(c_out_tid_length-1 downto 0);
  begin
    if rising_edge(clk) then
      if axis_from_width_adapter_out.tvalid='1' and  axis_from_width_adapter_in.tready='1' then
        -- valid data check it here.
        data_words_received <= data_words_received + 1;
        if axis_from_width_adapter_out.tlast='1' then
          packets_received  <= packets_received + 1;
        end if;
        if axis_from_width_adapter_out.tstart='1' then
          input_packet_length := to_integer(unsigned(axis_from_width_adapter_out.tuser)); -- trust Tuser, we'll find out if it's wrong if the generated data is wrong;
          cur_data_count := 1; -- this is used to generate output data verifications.
          output_packet_length := integer(ceil(real(input_packet_length*g_input_width_tdata)/real(g_output_width_tdata)));
          pkt_data_words := 1;
          next_bit_of_cdata := 0;
          tbits_expected       := input_packet_length*g_input_width_tdata;
          tbits_checked        := 0;
          --report "Input Packet Length is " & integer'image(input_packet_length) severity note;
        else
          pkt_data_words := pkt_data_words + 1;
        end if;
        next_bit_of_odata := 0;
        odata_check := (others => '0');
        while next_bit_of_odata<g_output_width_tdata loop
          temp_data := std_logic_vector(to_signed(cur_data_count,c_bit_width_of_counter));
          
          bits_to_use := minimum(c_bit_width_of_counter-next_bit_of_cdata,g_output_width_tdata-next_bit_of_odata);
          --if axis_from_width_adapter_out.tlast='1' then
          --  report "in loop bits_to_use=" & integer'image(bits_to_use) & "tbits_checked=" & integer'image(tbits_checked) & "tbits_expected=" & integer'image(tbits_expected) severity note;
          --end if;
          --report "next_bit_of_cdata=" & integer'image(next_bit_of_cdata) & " next_bit_of_odata=" & integer'image(next_bit_of_cdata) & " cur_data_count=" & integer'image(cur_data_count) & " bits_to_use=" & integer'image(bits_to_use);
          if (axis_from_width_adapter_out.tlast='1' and (g_output_width_tdata-next_bit_of_odata)<(c_bit_width_of_counter-next_bit_of_cdata)) or (axis_from_width_adapter_out.tlast='1' and tbits_checked=tbits_expected) then
            -- this is the last word, we can complete a previously started word or complete a full new word, but we can't start a parital new one.
            -- note in this case we deliberately leave next_bit_of_odata non zero as we need it for the tkeep calculation
            --report "exiting loop" severity note;
            exit;
          else
            --report "before: odata_check=0x" & to_hstring(odata_check) & " cur_data_count=" & integer'image(cur_data_count) & " next_bit_of_cdata=" & integer'image(next_bit_of_cdata) & " next_bit_of_odata=" & integer'image(next_bit_of_odata) & " bits_to_use=" & integer'image(bits_to_use) & " tbits_checked=" & integer'image(tbits_checked) severity note;
            tbits_checked := tbits_checked + bits_to_use;
            odata_check(next_bit_of_odata+bits_to_use-1 downto next_bit_of_odata) := temp_data(next_bit_of_cdata+bits_to_use-1 downto next_bit_of_cdata);
            next_bit_of_odata := next_bit_of_odata + bits_to_use;
            next_bit_of_cdata := next_bit_of_cdata + bits_to_use;
            if next_bit_of_cdata=c_bit_width_of_counter then
              -- get the next count
              if cur_data_count >=0 then
                cur_data_count := (-1 * (cur_data_count+1)); -- flip it negative
              else
                cur_data_count := (-1 * (cur_data_count-1)); -- flip it positive again and bigger by 1.
              end if;
              next_bit_of_cdata := 0;
            end if;
            --report "after: odata_check=0x" & to_hstring(odata_check) & " cur_data_count=" & integer'image(cur_data_count) & " next_bit_of_cdata=" & integer'image(next_bit_of_cdata) & " next_bit_of_odata=" & integer'image(next_bit_of_odata) & " tbits_checked=" & integer'image(tbits_checked) severity note;
          end if;
        end loop;
        if axis_from_width_adapter_out.tlast='1' then
          --report "out loop bits_to_use=" & integer'image(bits_to_use) & " next_bit_of_odata= " & integer'image(next_bit_of_odata) & " tbits_checked=" & integer'image(tbits_checked) & "tbits_expected=" & integer'image(tbits_expected) severity note;
          -- zero out any bits that we shouldn't have gotten
          if tbits_checked>tbits_expected then
            for idx in 1 to (tbits_checked-tbits_expected) loop
              odata_check(g_output_width_tdata-idx) := '0';
              next_bit_of_odata := next_bit_of_odata -1;
            end loop;
          end if;
        end if;
        tdest_check := std_logic_vector(to_unsigned(input_packet_length mod (2**axis_from_width_adapter_out.tdest'length),axis_from_width_adapter_out.tdest'length));
        tid_check   := std_logic_vector(to_unsigned(input_packet_length mod (2**axis_from_width_adapter_out.tid'length),axis_from_width_adapter_out.tid'length));
        
        check(axis_from_width_adapter_out.tdest=tdest_check,"tdest not as expected expected 0x" & to_hstring(tdest_check) & " Received 0x" & to_hstring(axis_from_width_adapter_out.tdest));
        check(axis_from_width_adapter_out.tid=tid_check,"tid not as expected 0x" & to_hstring(tid_check) & " Received 0x" & to_hstring(axis_from_width_adapter_out.tid));
        check(axis_from_width_adapter_out.tdata=odata_check,"tdata not asexpect expected 0x" & to_hstring(odata_check) & " Received 0x" & to_hstring(axis_from_width_adapter_out.tdata));
        
        tkeep_check := (others => '1');
        check(axis_from_width_adapter_out.tstrb=tkeep_check,"tstrb should be all '1'");
        if axis_from_width_adapter_out.tlast='1' then
          tkeep_check := (others => '0');
          check(pkt_data_words=output_packet_length,"Packet output length not as expected! Expected length: " & integer'image(output_packet_length) & " Received " & integer'image(pkt_data_words) & " words");
          
          for benable in 0 to tkeep_check'length-1 loop
            --report "bit_start_in_output=" & integer'image(bit_start_in_output) & " benable=" & integer'image(benable) & " benable+1 * 8=" & integer'image(((benable+1)*8)) severity note;
            if next_bit_of_odata>((benable)*8) then
              -- if any bit is used in the byte, leave tkeep '1' from the default.
              tkeep_check(benable) := '1';
            end if;
          end loop;
        end if;
        check(axis_from_width_adapter_out.tkeep=tkeep_check,"tkeep not as expected.  Expected 0x" & to_hstring(tkeep_check) & " Received 0x" & to_hstring(axis_from_width_adapter_out.tkeep));
      end if;
      if reset='1' then
        packets_received      <= 0;
        data_words_received   <= 0;
      end if;
    end if;
  end process data_check;
  

  wait_gen : process
  variable tempslv              : std_logic_vector(g_max_random_tready_wait-1 downto 0);
  variable rnd                  : RandomPType;
  begin
    rnd.InitSeed(rnd'instance_name);
    while true loop
      if running_test_case="constant_enable_nowait_4packets" then
        axis_from_width_adapter_in.tready <= '1'; -- always ready
      elsif running_test_case="random_wait_random_enable_random_packet_length" then
        axis_from_width_adapter_in.tready   <= '1';
        tempslv := rnd.RandSlv(tempslv'length);
        for idx in 0 to tempslv'length-1 loop
          if tempslv(idx)='1' then
            axis_from_width_adapter_in.tready <= '0';
            wait until clk'event and clk='1';
            axis_from_width_adapter_in.tready <= '1';
          end if;
        end loop;
      end if;
      wait until clk'event and clk='1';
    end loop;
    wait;
  end process wait_gen;

  error_check : process(clk)
  begin
    if clk'event and clk='1' then
      if reset='0' then
        check(error=0,"A FIFO Error as occured");
      end if;
    end if;
  end process error_check;
  

uut : entity siriushdl.axis_width_adapter_1_0
  generic map(
    g_input_width_tdata  => g_input_width_tdata,
    g_output_width_tdata => g_output_width_tdata,
    --g_input_has_start    => false,
    g_input_uses_tkeep   => false,
    g_use_tid            => true, -- we don't test the false case, as the block itself will always support tid/tuser/tdest, and the block that might not is the axi buffer which is seperately tested
    g_use_tuser          => true,
    g_use_tdest          => true
  )
  port map(
    i_clk             => clk,
    i_reset           => reset,
    i_worker_axis     => axis_to_width_adapter_in,
    o_worker_axis     => axis_to_width_adapter_out,
    o_controller_axis => axis_from_width_adapter_out,
    i_controller_axis => axis_from_width_adapter_in,
    o_width_adapt_error => error(0),
    o_out_fifo_ovf    => error(1),
    o_data_fifo_uf    => error(2),
    o_data_fifo_ovf   => error(3)
  );



  
end architecture tb_axis_width_adapter_1_0_arch;
