--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- --------------------------------------------------------------------------------
--
--------------------------------------------------------------------------------
-- Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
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

entity tb_math_mult_2_0 is
  generic ( 
    g_number_random_checks : integer := 100000;
    runner_cfg : string);
end entity tb_math_mult_2_0;


architecture tb_math_mult_2_0_arch of tb_math_mult_2_0 is
signal test_done                 : std_logic := '0';
signal clkA                      : std_logic := '0';
--signal clkB                      : std_logic := '0';
signal reset                     : std_logic := '0';

signal dqueue_intel_signed       : queue_t := new_queue; -- @suppress "signal dqueue_intel_signed is never written"
signal dqueue_intel_unsigned     : queue_t := new_queue; -- @suppress "signal dqueue_intel_unsigned is never written"


signal dataAI_signed             : signed(17 downto 0);
signal dataBI_signed             : signed(17 downto 0);
signal dataAI_unsigned           : unsigned(17 downto 0);
signal dataBI_unsigned           : unsigned(17 downto 0);
signal datavalid                 : std_logic;
signal pipe_test                 : std_logic_vector(7 downto 0);
signal intel_dataI_signed        : signed(35 downto 0);
signal intel_data_valid_signed   : std_logic;
signal intel_pipe_signed         : std_logic_vector(7 downto 0);
signal intel_dataI_unsigned      : unsigned(35 downto 0);
signal intel_data_valid_unsigned : std_logic;
signal intel_pipe_unsigned       : std_logic_vector(7 downto 0);

procedure checker_proc_signed (
  signal   queue      : inout queue_t; 
  constant ident      : string;
  signal   dataI      : in signed(35 downto 0);
  signal   data_valid : in std_logic ;
  signal   data_pipe  : in std_logic_vector(7 downto 0)
  ) is
variable ai                 : signed(17 downto 0);
variable bi                 : signed(17 downto 0);
variable cmult_testI        : signed(35 downto 0);
variable pipe_test          : std_logic_vector(7 downto 0);
begin
  -- This is Designed to be ran in a clocked process
  if data_valid='1' then
    ai              := pop(queue);
    bi              := pop(queue);
    pipe_test       := pop(queue);
    -- Implement a cmult without any fanciness like pipeline delays...
    cmult_testI     := resize(ai*bi,cmult_testI'length);
    check(cmult_testI = dataI,ident & ": signed I data incorrect.  Expected 0x" & to_hstring(cmult_testI) & " Received 0x" & to_hstring(dataI));
    check(pipe_test = data_pipe,ident & ": pipe data incorrect.  Expected 0x" & to_hstring(pipe_test) & " Received 0x" & to_hstring(data_pipe));
  end if;
end procedure checker_proc_signed;

procedure checker_proc_unsigned (
  signal   queue      : inout queue_t; 
  constant ident      : string;
  signal   dataI      : in unsigned(35 downto 0);
  signal   data_valid : in std_logic ;
  signal   data_pipe  : in std_logic_vector(7 downto 0)
  ) is
variable ai                 : unsigned(17 downto 0);
variable bi                 : unsigned(17 downto 0);
variable cmult_testI        : unsigned(35 downto 0);
variable pipe_test          : std_logic_vector(7 downto 0);
begin
  -- This is Designed to be ran in a clocked process
  if data_valid='1' then
    ai              := pop(queue);
    bi              := pop(queue);
    pipe_test       := pop(queue);
    -- Implement a cmult without any fanciness like pipeline delays...
    cmult_testI     := resize(ai*bi,cmult_testI'length);
    check(cmult_testI = dataI,ident & ": unsigned I data incorrect.  Expected 0x" & to_hstring(cmult_testI) & " Received 0x" & to_hstring(dataI));
    check(pipe_test = data_pipe,ident & ": pipe data incorrect.  Expected 0x" & to_hstring(pipe_test) & " Received 0x" & to_hstring(data_pipe));
  end if;
end procedure checker_proc_unsigned;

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


  -- We Test Both the unsigned/signed Intel Version at the same time
  uut_intel_signed : entity siriushdl.math_mult_2_0
    generic map(
      g_unsigned     => false,
      g_inputA_width => 18,
      g_inputB_width => 18,
      g_pipe_width   => pipe_test'length
    )
    port map(
      i_clk            => clkA,
      i_dataA_signed   => dataAI_signed,
      i_dataB_signed   => dataBI_signed,
      i_dataA_unsigned => (others=>'0'),
      i_dataB_unsigned => (others=>'0'),
      i_data_valid     => datavalid,
      i_pipe           => pipe_test,
      o_data_signed    => intel_dataI_signed,
      o_data_unsigned  => open,
      o_data_valid     => intel_data_valid_signed,
      o_pipe           => intel_pipe_signed
    );

  uut_intel_unsigned : entity siriushdl.math_mult_2_0
    generic map(
      g_unsigned     => true,
      g_inputA_width => 18,
      g_inputB_width => 18,
      g_pipe_width   => pipe_test'length
    )
    port map(
      i_clk            => clkA,
      i_dataA_signed   => (others=>'0'),
      i_dataB_signed   => (others=>'0'),
      i_dataA_unsigned => dataAI_unsigned,
      i_dataB_unsigned => dataBI_unsigned,
      i_data_valid     => datavalid,
      i_pipe           => pipe_test,
      o_data_signed    => open,
      o_data_unsigned  => intel_dataI_unsigned,
      o_data_valid     => intel_data_valid_unsigned,
      o_pipe           => intel_pipe_unsigned
    );

main : process
    variable rnd : RandomPType;
    variable randsignedA18   : signed(17 downto 0);
    variable randsignedB18   : signed(17 downto 0);
    variable randunsignedA18 : unsigned(17 downto 0);
    variable randunsignedB18 : unsigned(17 downto 0);
    variable randpipe        : std_logic_vector(7 downto 0);
    variable rand_delayslv   : std_logic_vector(4 downto 0);
    variable rand_delay      : integer;
  begin
    
    test_runner_setup(runner, runner_cfg);
    while test_suite loop
      rnd.InitSeed(rnd'instance_name);
      test_done               <= '0';
      datavalid               <= '0';
      dataAI_signed           <= (others => '0');
      dataBI_signed           <= (others => '0');
      reset                   <= '1';
      wait for 1 us;
      reset                   <= '0';
      if run("RandNumCheck") then
        wait until clkA'event and clkA='1';
        for idx in 0 to g_number_random_checks-1 loop
          randsignedA18                           := signed(rnd.RandSlv(randsignedA18'length));
          randsignedB18                           := signed(rnd.RandSlv(randsignedB18'length));
          randunsignedA18                         := unsigned(rnd.RandSlv(randunsignedA18'length));
          randunsignedB18                         := unsigned(rnd.RandSlv(randunsignedB18'length));
          dataAI_signed                           <= randsignedA18;
          dataBI_signed                           <= randsignedB18;
          dataAI_unsigned                         <= randunsignedA18;
          dataBI_unsigned                         <= randunsignedB18;
          randpipe                                := rnd.RandSlv(randpipe'length);
          rand_delayslv                           := rnd.RandSlv(rand_delayslv'length);
          push(dqueue_intel_signed,randsignedA18);  -- Push AI and BI
          push(dqueue_intel_signed,randsignedB18);
          push(dqueue_intel_unsigned,randunsignedA18);  -- Push AI and BI
          push(dqueue_intel_unsigned,randunsignedB18);
          -- Push the expected Pipe Value
          pipe_test                               <= randpipe;
          push(dqueue_intel_signed,randpipe);
          push(dqueue_intel_unsigned,randpipe);
          --report "Added Data #" & integer'image(idx) & " Xilinx Queue Length Bytes " & integer'image(length(dqueue_intel_signed)) severity note;
          --report "Added Data #" & integer'image(idx) & " Intel Queue Length Bytes " & integer'image(length(dqueue_intel_unsigned)) severity note;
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
        if is_empty(dqueue_intel_signed) and is_empty(dqueue_intel_unsigned) then
          report "Queues Emptied as Expected" severity note;
        end if;
        check(is_empty(dqueue_intel_signed),"Intel Signed Queue did not Empty not all data processed!");
        check(is_empty(dqueue_intel_unsigned),"Intel Unsigned Queue did not Empty not all data processed!");  
      end if;
    end loop;       
    test_runner_cleanup(runner); -- Simulation ends here
    wait;
  end process main;

check_data : process (clkA)
begin
  if rising_edge(clkA) then
    if reset='0' then
      checker_proc_signed(dqueue_intel_signed,"Intel Signed",intel_dataI_signed,intel_data_valid_signed,intel_pipe_signed);
      checker_proc_unsigned(dqueue_intel_unsigned,"Intel Unsigned",intel_dataI_unsigned,intel_data_valid_unsigned,intel_pipe_unsigned);
    end if;
  end if;
end process;

end architecture tb_math_mult_2_0_arch;
