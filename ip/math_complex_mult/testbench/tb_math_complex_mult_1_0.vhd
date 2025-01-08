--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:   tb_math_complex_mult_1_0
-- Created by: Matthew Schiller
-- Created on: December 28, 2022
-- Description: Testbench for multiplier
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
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

entity tb_math_complex_mult_1_0 is
  generic ( 
    g_number_random_checks : integer := 1000;
    g_conjB                : boolean := false;
    runner_cfg : string);
end entity tb_math_complex_mult_1_0;


architecture tb_math_complex_mult_1_0_arch of tb_math_complex_mult_1_0 is
signal test_done            : std_logic := '0';
signal clkA                 : std_logic := '0';
--signal clkB                 : std_logic := '0';
signal reset                : std_logic := '0';

signal dqueue_xilinx        : queue_t := new_queue; -- @suppress "signal dqueue_xilinx is never written"
signal dqueue_intel         : queue_t := new_queue; -- @suppress "signal dqueue_intel is never written"


signal dataAI               : signed(17 downto 0);
signal dataAQ               : signed(17 downto 0);
signal dataBI               : signed(16 downto 0);
signal dataBQ               : signed(16 downto 0);
signal datavalid            : std_logic;
signal pipe_test            : std_logic_vector(7 downto 0);
signal xilinx_dataI         : signed(35 downto 0);
signal xilinx_dataQ         : signed(35 downto 0);
signal xilinx_data_valid    : std_logic;
signal xilinx_pipe          : std_logic_vector(7 downto 0);
signal intel_dataI          : signed(35 downto 0);
signal intel_dataQ          : signed(35 downto 0);
signal intel_data_valid     : std_logic;
signal intel_pipe           : std_logic_vector(7 downto 0);

procedure checker_proc (
  signal queue : inout queue_t; 
  constant ident : string;
  signal dataI: in signed(35 downto 0);
  signal dataQ: in signed(35 downto 0); 
  signal data_valid : in std_logic ;
  signal data_pipe: in std_logic_vector(7 downto 0)
  ) is
variable ai                 : signed(17 downto 0);
variable aq                 : signed(17 downto 0);
variable bi                 : signed(16 downto 0);
variable bq                 : signed(16 downto 0);
variable cmult_testI        : signed(35 downto 0);
variable cmult_testQ        : signed(35 downto 0);
variable pipe_test          : std_logic_vector(7 downto 0);
begin
  -- This is Designed to be ran in a clocked process
  if data_valid='1' then
    ai              := pop(queue);
    bi              := pop(queue);
    aq              := pop(queue);

    bq              := pop(queue);
    pipe_test       := pop(queue);
    -- Implement a cmult without any fanciness like pipeline delays...
    if g_conjB then
      cmult_testI   := resize(ai*bi,cmult_testI'length) + resize(aq*bq,cmult_testI'length);
      cmult_testQ   := resize(aq*bi,cmult_testI'length) - resize(ai*bq,cmult_testI'length);
    else
      cmult_testI   := resize(ai*bi,cmult_testI'length) - resize(aq*bq,cmult_testI'length);
      cmult_testQ   := resize(ai*bq,cmult_testI'length) + resize(aq*bi,cmult_testI'length);
    end if;
    check(cmult_testI = dataI,ident & ": I data incorrect.  Expected 0x" & to_hstring(cmult_testI) & " Received 0x" & to_hstring(dataI));
    check(cmult_testQ = dataQ,ident & ": Q data incorrect.  Expected 0x" & to_hstring(cmult_testQ) & " Received 0x" & to_hstring(dataQ));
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


  -- We Test Both the Xilinx and Intel Version at the same time
  uut_xilinx : entity siriushdl.math_complex_mult_1_0
    generic map(
      g_is_xilinx    => true,
      g_inputA_width => 18, -- we only test size 18/17
      g_inputB_width => 17,
      g_conjB        => g_conjB,
      g_pipe_width   => pipe_test'length
    )
    port map(
      i_clk        => clkA,
      i_dataA_real => dataAI,
      i_dataA_imag => dataAQ,
      i_dataB_real => dataBI,
      i_dataB_imag => dataBQ,
      i_data_valid => datavalid,
      i_pipe       => pipe_test,
      o_data_real  => xilinx_dataI,
      o_data_imag  => xilinx_dataQ,
      o_data_valid => xilinx_data_valid,
      o_pipe       => xilinx_pipe
    );

  uut_intel : entity siriushdl.math_complex_mult_1_0
    generic map(
      g_is_xilinx    => false,
      g_inputA_width => 18, -- we only test size 18/17
      g_inputB_width => 17,
      g_conjB        => g_conjB,
      g_pipe_width   => pipe_test'length
    )
    port map(
      i_clk        => clkA,
      i_dataA_real => dataAI,
      i_dataA_imag => dataAQ,
      i_dataB_real => dataBI,
      i_dataB_imag => dataBQ,
      i_data_valid => datavalid,
      i_pipe       => pipe_test,
      o_data_real  => intel_dataI,
      o_data_imag  => intel_dataQ,
      o_data_valid => intel_data_valid,
      o_pipe       => intel_pipe
    );

main : process
    variable rnd : RandomPType;
    variable randsigned18 : signed(17 downto 0);
    variable randsigned17 : signed(16 downto 0);
    variable randpipe     : std_logic_vector(7 downto 0);
    variable rand_delayslv: std_logic_vector(4 downto 0);
    variable rand_delay   : integer;
  begin
    
    test_runner_setup(runner, runner_cfg);
    while test_suite loop
      rnd.InitSeed(rnd'instance_name);
      test_done               <= '0';
      datavalid               <= '0';
      dataAI                  <= (others => '0');
      dataAQ                  <= (others => '0');
      dataBI                  <= (others => '0');
      dataBQ                  <= (others => '0');
      reset                   <= '1';
      wait for 1 us;
      reset                   <= '0';
      if run("RandNumCheck") then
        wait until clkA'event and clkA='1';
        for idx in 0 to g_number_random_checks-1 loop
          randsigned18                            := signed(rnd.RandSlv(randsigned18'length));
          randsigned17                            := signed(rnd.RandSlv(randsigned17'length));
          dataAI                                  <= randsigned18;
          dataBI                                  <= randsigned17;
          randpipe                                := rnd.RandSlv(randpipe'length);
          rand_delayslv                           := rnd.RandSlv(rand_delayslv'length);
          push(dqueue_xilinx,randsigned18);  -- Push AI and BI
          push(dqueue_xilinx,randsigned17);
          push(dqueue_intel,randsigned18);  -- Push AI and BI
          push(dqueue_intel,randsigned17);
          randsigned18                            := signed(rnd.RandSlv(randsigned18'length));
          randsigned17                            := signed(rnd.RandSlv(randsigned17'length));
          dataAQ                                  <= randsigned18;
          dataBQ                                  <= randsigned17;
          push(dqueue_xilinx,randsigned18);  -- Push AQ and BQ
          push(dqueue_xilinx,randsigned17);
          push(dqueue_intel,randsigned18);  -- Push AQ and BQ
          push(dqueue_intel,randsigned17);
          -- Push the expected Pipe Value
          pipe_test                               <= randpipe;
          push(dqueue_xilinx,randpipe);
          push(dqueue_intel,randpipe);
          report "Added Data #" & integer'image(idx) & " Xilinx Queue Length Bytes " & integer'image(length(dqueue_xilinx)) severity note;
          report "Added Data #" & integer'image(idx) & " Intel Queue Length Bytes " & integer'image(length(dqueue_intel)) severity note;
          if rand_delayslv(4)='1' then
            rand_delayslv                         := (others => '0'); -- Make it more likely that there will be no delay between samples.
          end if;
          rand_delay                              := to_integer(unsigned(rand_delayslv));
          datavalid                               <= '1';
          wait until clkA'event and clkA='1';
          datavalid                               <= '0';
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
  if rising_edge(clkA) then
    if reset='0' then
      checker_proc(dqueue_xilinx,"Xilinx",xilinx_dataI,xilinx_dataQ,xilinx_data_valid,xilinx_pipe);
      checker_proc(dqueue_intel,"Intel",intel_dataI,intel_dataQ,intel_data_valid,intel_pipe);
    end if;
  end if;
end process;

end architecture tb_math_complex_mult_1_0_arch;
