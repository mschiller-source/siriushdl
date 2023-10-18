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
-- Copyright NRAO 10/17/2023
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
    g_input_width_tdata       : natural := 16;  -- NOTE TSTRB, are NOT supported by this block and are not handled, output TSTRB will be '1' and input TSTRB will be ignored.   A wrapper for this block or a derivative could be made to support those signals
                                                -- Because this block can support non-standard sizes (eg 18 bits), the block will round up TSTRB/TKEEP to next higher multiple of 8
                                                -- we will never use TSTRB (always set to '1') on output, and ignored on input.  But output Tkeep will be set based on used bits.
                                                
    g_output_width_tdata      : natural := 32;
    runner_cfg                : string := runner_cfg_default);
end entity tb_axis_width_adapter_1_0;

architecture tb_axis_width_adapter_1_0_arch of tb_axis_width_adapter_1_0 is
signal clk          : std_logic := '0';
signal reset        : std_logic := '1';
signal test_done    : std_logic := '0';

constant c_in_data_length               : integer := g_input_width_tdata;
constant c_in_tstrb_tkeep_length        : integer := c_in_data_length/8; -- this might not be correct if c_data_length isn't a multiple of 8... think before changing c_data_length....
constant c_in_tuser_length              : integer := 16;
constant c_in_tid_length                : integer := 4;
constant c_in_tdest_length              : integer := 8;

constant c_out_data_length              : integer := g_output_width_tdata;
constant c_out_tstrb_tkeep_length       : integer := c_out_data_length/8; -- this might not be correct if c_data_length isn't a multiple of 8... think before changing c_data_length....
constant c_out_tuser_length             : integer := c_in_tuser_length;
constant c_out_tid_length               : integer := c_in_tid_length;
constant c_out_tdest_length             : integer := c_in_tdest_length;


signal axis_to_width_adapter_in     : t_axi_s_c_to_w(tdata(c_in_data_length-1 downto 0),tstrb(c_in_tstrb_tkeep_length-1 downto 0),tkeep(c_in_tstrb_tkeep_length-1 downto 0),tid(c_in_tid_length-1 downto 0),tuser(c_in_tuser_length-1 downto 0),tdest(c_in_tdest_length-1 downto 0));
signal axis_to_width_adapter_out    : t_axi_s_w_to_c;
signal axis_from_width_adapter_out  : t_axi_s_c_to_w(tdata(c_out_data_length-1 downto 0),tstrb(c_out_tstrb_tkeep_length-1 downto 0),tkeep(c_out_tstrb_tkeep_length-1 downto 0),tid(c_out_tid_length-1 downto 0),tuser(c_out_tuser_length-1 downto 0),tdest(c_out_tdest_length-1 downto 0));
signal axis_from_width_adapter_in   : t_axi_s_w_to_c;
signal error                        : unsigned(2 downto 0);

procedure gen_counting_data_axis (signal clk : in std_logic; signal axis_out : out t_axi_s_c_to_w; signal axis_in : in t_axi_s_w_to_c; variable input_count : integer; constant use_rand_enable : boolean) is
  variable bit_width_of_counter : integer;
  variable cur_data_count       : integer;
  variable cur_data_bit         : integer;
  variable temp_data            : std_logic_vector(minimum(g_input_width_tdata,g_output_width_tdata)-1 downto 0);
  variable temp_data_bits_left  : integer;
  variable tempint              : integer;
  begin
    report "Sending Message length=" & integer'image(input_count) severity note;
    bit_width_of_counter        := minimum(g_input_width_tdata,g_output_width_tdata);
    cur_data_count              := 1;
    cur_data_bit                := g_input_width_tdata;
    temp_data_bits_left         := 0;
    wait until clk'event and clk='1';
    -- we need to generate a counting pattern that accounts for the smallest bit width
    -- if g_input_width_tdata<g_output_width_tdata then we want counting patterns based on g_input_width otherwise g_output_width
    for d_idx in 1 to input_count loop
      --report "d_idx = " & integer'image(d_idx) severity note;
      temp_data := std_logic_vector(to_signed(cur_data_count,bit_width_of_counter));
      cur_data_bit := g_input_width_tdata;
      if temp_data_bits_left>0 then
        -- we need to consume a data word from the last run around the loop
        tempint := minimum(temp_data_bits_left,cur_data_bit); -- we'll consume as much as we can of this word
        axis_out.tdata(cur_data_bit-1 downto cur_data_bit-tempint) <= temp_data(temp_data_bits_left-1 downto temp_data_bits_left-tempint);
        --report "partial start word cur_data_count = " & integer'image(cur_data_count) & " temp_Data_bits_left=" & integer'image(temp_data_bits_left) severity note;
        temp_data_bits_left := temp_data_bits_left - tempint;
        cur_data_bit := cur_data_bit - tempint;
        if temp_data_bits_left=0 then
          if cur_data_count >=0 then
            cur_data_count := (-1 * (cur_data_count+1)); -- flip it negative
          else
            cur_data_count := (-1 * (cur_data_count-1)); -- flip it positive again and bigger by 1.
          end if;
          temp_data := std_logic_vector(to_signed(cur_data_count,bit_width_of_counter));   
        end if;
      end if;

      if temp_data_bits_left=0 then
          -- attempt to consume whole words.

        --report "cur_data_count = " & integer'image(cur_data_count) severity note;
        while cur_data_bit>=bit_width_of_counter loop
          -- fill tdata with a counting pattern up until we run out of data
          temp_data := std_logic_vector(to_signed(cur_data_count,bit_width_of_counter));
          axis_out.tdata(cur_data_bit-1 downto cur_data_bit-bit_width_of_counter) <= temp_data;
          --report "cur_data_count = " & integer'image(cur_data_count) & " cur_data_bit =" & integer'image(cur_data_bit) & " bit_width_of_counter=" & integer'image(bit_width_of_counter) severity note;
          cur_data_bit := cur_data_bit - bit_width_of_counter;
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
      if cur_data_bit>0 and temp_data_bits_left=0 then
        -- we need a partial word to full up tdata
        --report "filling word cur_data_bit=" & integer'image(cur_data_bit) & " temp_Data_bits_left=" & integer'image(temp_data_bits_left);
        axis_out.tdata(cur_data_bit-1 downto 0) <= temp_data(temp_data'length-1 downto temp_data'length-cur_data_bit);
        -- we haven't used all of this temp data so set a variable so we know how much is left
        temp_data_bits_left := temp_data'length-cur_data_bit;
      end if;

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
        axis_out.tdest  <= std_logic_vector(to_unsigned(input_count,axis_out.tdest'length));
        axis_out.tid  <= std_logic_vector(to_unsigned(input_count,axis_out.tid'length));
      end if;
      wait until clk'event and clk='1' and axis_in.tready='1';
      axis_out.tvalid <= '0';
      if use_rand_enable then
        null; -- TODO: ADD random spacing between enables here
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
  variable rnd              : RandomPType;
  variable packet_len       : integer; 
  variable expected_packets : integer;
  variable expected_data    : integer;
  variable temp_int         : integer;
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
        report "plen=" & integer'image(packet_len) & " temp_int=" & integer'image(temp_int) & " Expected Data=" & integer'image(expected_data) severity note;
        gen_counting_data_axis(clk,axis_to_width_adapter_in,axis_to_width_adapter_out, packet_len, false);
        packet_len := 32; 
        temp_int := packet_len*g_input_width_tdata; -- total number of bits; 
        expected_data := expected_data + integer(ceil(real(temp_int)/real(g_output_width_tdata)));
        report "plen=" & integer'image(packet_len) & " temp_int=" & integer'image(temp_int) & " Expected Data=" & integer'image(expected_data) severity note;
        gen_counting_data_axis(clk,axis_to_width_adapter_in,axis_to_width_adapter_out, packet_len, false);
        packet_len := 7;
        temp_int := packet_len*g_input_width_tdata; -- total number of bits; 
        expected_data := expected_data + integer(ceil(real(temp_int)/real(g_output_width_tdata)));
        report "plen=" & integer'image(packet_len) & " temp_int=" & integer'image(temp_int) & " Expected Data=" & integer'image(expected_data) severity note;
        gen_counting_data_axis(clk,axis_to_width_adapter_in,axis_to_width_adapter_out, packet_len, false);
        packet_len := 9;
        temp_int := packet_len*g_input_width_tdata; -- total number of bits; 
        expected_data := expected_data + integer(ceil(real(temp_int)/real(g_output_width_tdata)));
        report "plen=" & integer'image(packet_len) & " temp_int=" & integer'image(temp_int) & " Expected Data=" & integer'image(expected_data) severity note;
        gen_counting_data_axis(clk,axis_to_width_adapter_in,axis_to_width_adapter_out, packet_len, false);
        wait for 2 us;
        
        check(packets_received=expected_packets,"Did not received all expected packets expected: " & integer'image(expected_packets) & " received: " & integer'image(packets_received));
        check(data_words_received=expected_data,"Did not receive all expected data words expected: " & integer'image(expected_data) & " received: " & integer'image(data_words_received));
      end if;
    end loop;
    test_done <= '1';
    test_runner_cleanup(runner); -- Simulation ends here
    wait;
  end process main_proc;
  
  data_check : process(clk)
  begin
    if rising_edge(clk) then
      if axis_from_width_adapter_out.tvalid='1' and  axis_from_width_adapter_in.tready='1' then
        -- valid data check it here.
        data_words_received <= data_words_received + 1;
        if axis_from_width_adapter_out.tlast='1' then
          packets_received  <= packets_received + 1;
        end if;
      end if;
      if reset='1' then
        packets_received      <= 0;
        data_words_received   <= 0;
      end if;
    end if;
  end process;



  wait_gen : process
  begin
    while true loop
      if running_test_case="constant_enable_nowait_4packets" then
        axis_from_width_adapter_in.tready <= '1'; -- always ready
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
    o_out_fifo_ovf    => error(0),
    o_data_fifo_uf    => error(1),
    o_data_fifo_ovf   => error(2)
  );



  
end architecture tb_axis_width_adapter_1_0_arch;
