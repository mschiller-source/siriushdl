--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  tb_math_complex_mult_altiq_dual_1_0
-- Created by: Matthew Schiller
-- Created on: December 29, 2022
-- Description: Implements a complex multiplier test bench
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.fixed_float_types.all;
use ieee.fixed_pkg.all;


library vunit_lib; 
context vunit_lib.vunit_context;
use vunit_lib.queue_pkg;


library osvvm;
use osvvm.RandomPkg.all;

library SiriusHDL;
use SiriusHDL.pkg_sirius_def.all;

entity tb_math_complex_mult_altiq_dual_1_0 is
  generic ( 
    g_number_random_checks : integer := 1000;
    runner_cfg : string);
end entity tb_math_complex_mult_altiq_dual_1_0;


architecture tb_math_complex_mult_altiq_dual_1_0_arch of tb_math_complex_mult_altiq_dual_1_0 is
signal test_done            : std_logic := '0';
signal clkA                 : std_logic := '0';
--signal clkB                 : std_logic := '0';
signal reset                : std_logic := '0';

signal dqueue_xilinx        : queue_t := new_queue; -- @suppress "signal dqueue_xilinx is never written"
signal dqueue_intel         : queue_t := new_queue; -- @suppress "signal dqueue_intel is never written"


signal dataA                : signed_array(1 downto 0)(17 downto 0);
signal dataB                : signed_array(1 downto 0)(16 downto 0);
signal time_mult_flag       : std_logic;
signal datavalid            : std_logic;
signal pipe_test            : std_logic_vector(7 downto 0);
signal xilinx_data          : signed_array(1 downto 0)(35 downto 0);
signal xilinx_data_valid    : std_logic;
signal xilinx_pipe          : std_logic_vector(7 downto 0);
signal xilinx_time_mult_flag: std_logic;
signal xilinx_seq_error     : std_logic;

signal intel_data          : signed_array(1 downto 0)(35 downto 0);
signal intel_data_valid    : std_logic;
signal intel_pipe          : std_logic_vector(7 downto 0);
signal intel_time_mult_flag: std_logic;
signal intel_seq_error     : std_logic;

type t_checker_record is
record
  ai                 : signed_array(1 downto 0)(17 downto 0);
  aq                 : signed_array(1 downto 0)(17 downto 0);
  bi                 : signed_array(1 downto 0)(16 downto 0);
  bq                 : signed_array(1 downto 0)(16 downto 0);
  expected_dflag     : std_logic;
end record;
function init_checker_state return t_checker_record is
variable cs : t_checker_record;
begin
  cs.ai := (others => (others => '0'));
  cs.aq := (others => (others => '0'));
  cs.bi := (others => (others => '0'));
  cs.bq := (others => (others => '0'));
  cs.expected_dflag := '0';
  return cs;
end function init_checker_state;

shared variable intel_checker_state  : t_checker_record := init_checker_state;
shared variable xilinx_checker_state : t_checker_record := init_checker_state;

procedure checker_proc (
  signal queue : inout queue_t; 
  constant ident    : string;
  variable checker_state : inout t_checker_record;
  signal data       : in signed_array(1 downto 0)(35 downto 0);
  signal data_valid : in std_logic;
  signal data_pipe  : in std_logic_vector(7 downto 0);
  signal data_flag  : in std_logic
  ) is
variable cmult_test         : signed(35 downto 0);

variable pipe_test          : std_logic_vector(7 downto 0);
begin
  -- This is Designed to be ran in a clocked process
  if data_valid='1' then
    if checker_state.expected_dflag='1' then
      report ident & ":Expecting dflag=1" severity note;
    else
      report ident & ":Expecting dflag=0" severity note;
    end if;
    check(checker_state.expected_dflag=data_flag,ident &": Unexpected Data flag state");
    if data_flag='0' then -- it's the I component grab them
      checker_state.ai(0)           := pop(queue);
      checker_state.bi(0)           := pop(queue);
      checker_state.ai(1)           := pop(queue);
      checker_state.bi(1)           := pop(queue);
      --grab the Q data
      checker_state.aq(0)           := pop(queue);
      checker_state.bq(0)           := pop(queue);
      checker_state.aq(1)           := pop(queue);
      checker_state.bq(1)           := pop(queue);
      for idx in 0 to 1 loop
        cmult_test     := resize(checker_state.ai(idx)*checker_state.bi(idx),cmult_test'length) - resize(checker_state.aq(idx)*checker_state.bq(idx),cmult_test'length); -- calc real component
        check(cmult_test = data(idx),ident & ": Ch" & integer'image(idx) & " IData incorrect.  Expected 0x" & to_hstring(cmult_test) & " Received 0x" & to_hstring(data(idx)));
      end loop;
     
      checker_state.expected_dflag  := '1';
    else
      for idx in 0 to 1 loop
        cmult_test     := resize(checker_state.ai(idx)*checker_state.bq(idx),cmult_test'length) + resize(checker_state.aq(idx)*checker_state.bi(idx),cmult_test'length); -- calc imag(q) component
        check(cmult_test = data(idx),ident & ": Ch" & integer'image(idx) & " QData incorrect.  Expected 0x" & to_hstring(cmult_test) & " Received 0x" & to_hstring(data(idx)));
      end loop;
      checker_state.expected_dflag  := '0';
    end if;
    pipe_test       := pop(queue);
    check(pipe_test = data_pipe,ident & ": pipe data incorrect.  Expected 0x" & to_hstring(pipe_test) & " Received 0x" & to_hstring(data_pipe));
  end if;
end procedure checker_proc;

begin

  clkA_gen : process
  begin
    clkA <= '0';
    wait for 3.66 nS;
    clkA <= '1';
    wait for 3.66 nS;
    if test_done='1' then
      wait;
    end if;
  end process clkA_gen;


  uut_xilinx : entity siriushdl.math_complex_mult_altiq_dual_1_0
    generic map(
      g_is_xilinx         => true,
      g_inputA_width      => 18,
      g_inputB_width      => 17,
      g_pipe_width        => pipe_test'length
    )
    port map(
      i_clk               => clkA,
      i_reset             => reset,
      i_dataA             => dataA,
      i_dataB             => dataB,
      i_time_mult_flag    => time_mult_flag,
      i_data_valid        => datavalid,
      i_pipe              => pipe_test,
      o_data              => xilinx_data,
      o_time_mult_flag    => xilinx_time_mult_flag,
      o_data_valid        => xilinx_data_valid,
      o_pipe              => xilinx_pipe,
      o_iq_sequence_error => xilinx_seq_error
    );
  
  uut_intel : entity siriushdl.math_complex_mult_altiq_dual_1_0
    generic map(
      g_is_xilinx         => false,
      g_inputA_width      => 18,
      g_inputB_width      => 17,
      g_pipe_width        => pipe_test'length
    )
    port map(
      i_clk               => clkA,
      i_reset             => reset,
      i_dataA             => dataA,
      i_dataB             => dataB,
      i_time_mult_flag    => time_mult_flag,
      i_data_valid        => datavalid,
      i_pipe              => pipe_test,
      o_data              => intel_data,
      o_time_mult_flag    => intel_time_mult_flag,
      o_data_valid        => intel_data_valid,
      o_pipe              => intel_pipe,
      o_iq_sequence_error => intel_seq_error
    );

main : process
    variable rnd          : RandomPType;
    variable randsigned18 : signed(17 downto 0);
    variable randsigned17 : signed(16 downto 0);
    variable randpipeA    : std_logic_vector(7 downto 0);
    variable randpipeB    : std_logic_vector(7 downto 0);
    variable rand_delayslv: std_logic_vector(4 downto 0);
    variable rand_delay   : integer;
  begin
    
    test_runner_setup(runner, runner_cfg);
    while test_suite loop
      rnd.InitSeed(rnd'instance_name);
      test_done               <= '0';
      datavalid               <= '0';
      dataA(0)                <= (others => '0');
      dataA(1)                <= (others => '0');
      dataB(0)                <= (others => '0');
      dataB(1)                <= (others => '0');
      time_mult_flag          <= '0';
      reset                   <= '1';
      wait for 1 us;
      reset                   <= '0';
      if run("RandNumCheck") then
        wait until clkA'event and clkA='1';
        for idx in 0 to g_number_random_checks-1 loop
          randsigned18                            := signed(rnd.RandSlv(randsigned18'length));
          randsigned17                            := signed(rnd.RandSlv(randsigned17'length));
          dataA(0)                                <= randsigned18;
          dataB(0)                                <= randsigned17;
          push(dqueue_xilinx,randsigned18);  -- Push AI0 and BI0
          push(dqueue_xilinx,randsigned17);
          push(dqueue_intel,randsigned18);  -- Push AI0 and BI0
          push(dqueue_intel,randsigned17);
          randsigned18                            := signed(rnd.RandSlv(randsigned18'length));
          randsigned17                            := signed(rnd.RandSlv(randsigned17'length));
          dataA(1)                                <= randsigned18;
          dataB(1)                                <= randsigned17;
          push(dqueue_xilinx,randsigned18);  -- Push AI1 and BI1
          push(dqueue_xilinx,randsigned17);
          push(dqueue_intel,randsigned18);  -- Push AI1 and BI1
          push(dqueue_intel,randsigned17);
          datavalid                               <= '1';
          time_mult_flag                          <= '0';
          randpipeA                               := rnd.RandSlv(randpipeA'length);
          pipe_test                               <= randpipeA;
          wait until clkA'event and clkA='1';
          randsigned18                            := signed(rnd.RandSlv(randsigned18'length));
          randsigned17                            := signed(rnd.RandSlv(randsigned17'length));
          dataA(0)                                <= randsigned18;
          dataB(0)                                <= randsigned17;
          push(dqueue_xilinx,randsigned18);  -- Push AQ0 and BQ0
          push(dqueue_xilinx,randsigned17);
          push(dqueue_intel,randsigned18);  -- Push AQ0 and BQ0
          push(dqueue_intel,randsigned17);
          randsigned18                            := signed(rnd.RandSlv(randsigned18'length));
          randsigned17                            := signed(rnd.RandSlv(randsigned17'length));
          dataA(1)                                <= randsigned18;
          dataB(1)                                <= randsigned17;
          push(dqueue_xilinx,randsigned18);  -- Push AQ1 and BQ1
          push(dqueue_xilinx,randsigned17);
          push(dqueue_intel,randsigned18);  -- Push AQ1 and BQ1
          push(dqueue_intel,randsigned17);
          datavalid                               <= '1';
          time_mult_flag                          <= '1';
          randpipeB                               := rnd.RandSlv(randpipeB'length);
          pipe_test                               <= randpipeB;
          push(dqueue_xilinx,randpipeA);
          push(dqueue_xilinx,randpipeB);
          push(dqueue_intel,randpipeA);
          push(dqueue_intel,randpipeB);          
          report "Added Data #" & integer'image(idx) & " Xilinx Queue Length Bytes " & integer'image(length(dqueue_xilinx)) severity note;
          report "Added Data #" & integer'image(idx) & " Intel Queue Length Bytes " & integer'image(length(dqueue_intel)) severity note;
          wait until clkA'event and clkA='1';
          datavalid                               <= '0';
          rand_delayslv                           := rnd.RandSlv(rand_delayslv'length);
          if rand_delayslv(4)='1' then
            rand_delayslv                         := (others => '0'); -- Make it more likely that there will be no delay between samples.
          end if;
          rand_delay                              := to_integer(unsigned(rand_delayslv));
          while rand_delay>0 loop
            wait until clkA'event and clkA='1';
            rand_delay                            := rand_delay -1;
          end loop;
        end loop;
        wait for 1 us;
        if is_empty(dqueue_xilinx) and is_empty(dqueue_intel) then
          report "Queues Emptied as Expected" severity note;
        end if;
        check(is_empty(dqueue_xilinx),"Xilinx Queue did not Empty not all data processed!");
        check(is_empty(dqueue_intel),"Xilinx Queue did not Empty not all data processed!");  
      end if;
    end loop;       
    test_runner_cleanup(runner); -- Simulation ends here
    wait;
  end process main;

check_data : process (clkA)
begin
  if falling_edge(clkA) then
    if reset='0' then
      checker_proc(dqueue_xilinx,"Xilinx",xilinx_checker_state,xilinx_data,xilinx_data_valid,xilinx_pipe,xilinx_time_mult_flag);
      checker_proc(dqueue_intel,"Intel",intel_checker_state,intel_data,intel_data_valid,intel_pipe,intel_time_mult_flag);
      
      -- Right now we don't test the error flag
      check(intel_seq_error='0',"Intel Sequence Error occurred");
      check(xilinx_seq_error='0',"Intel Sequence Error occurred");

    end if;
  end if;
end process;

end architecture tb_math_complex_mult_altiq_dual_1_0_arch;
