--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  tb_math_log10_axis_1_0
-- Created by: Matthew Schiller
-- Created on: October 6, 2023
-- Description: Testbench for log10 axis block
-- 
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.fixed_float_types.all;
use ieee.fixed_pkg.all;
use ieee.math_real.all;
library siriushdl;
use siriushdl.pkg_sirius_axi_def.all;
library vunit_lib; 
context vunit_lib.vunit_context;
use vunit_lib.queue_pkg;


library osvvm;
use osvvm.RandomPkg.all;

library SiriusHDL;
use SiriusHDL.pkg_sirius_def.all;

entity tb_math_log10_1_0 is
  generic ( 
    g_input_width               : natural := 32;
    g_out_fractional_bits       : natural := 8;
    g_residual_bits             : natural := 10;   -- Defined the loop up table size, the width will be automatically calculated based on the output_multiply
    g_output_multiply           : integer := 10;   -- can optionaly multiply by 1, 10, or 20 (note block is not sized for any other values).
    g_number_random_checks : integer := 10000;
    runner_cfg : string);
end entity tb_math_log10_1_0;


architecture tb_math_log10_1_0_arch of tb_math_log10_1_0 is
signal test_done            : std_logic := '0';
signal clkA                 : std_logic := '0';
--signal clkB                 : std_logic := '0';
signal reset                : std_logic := '0';

signal dqueue               : queue_t := new_queue; -- @suppress "signal dqueue_xilinx is never written"
signal dqueue_axis          : queue_t := new_queue;


signal dataI                : unsigned(g_input_width-1 downto 0);

signal datavalid            : std_logic;
signal pipe_test            : std_logic_vector(7 downto 0);
signal dout                 : ufixed(f_log2_ceil(g_input_width)+2 downto (-g_out_fractional_bits));
signal dout_valid           : std_logic;
signal dout_pipe            : std_logic_vector(7 downto 0);
signal dout_axis            : ufixed(f_log2_ceil(g_input_width)+2 downto (-g_out_fractional_bits));
signal dout_axis_valid      : std_logic;
signal dout_axis_pipe       : std_logic_vector(7 downto 0);
constant c_data_out_width     : integer := f_log2_ceil(g_input_width)+3+g_out_fractional_bits;
constant c_in_tstrb_tkeep_length : integer := integer(ceil(real(g_input_width)/8.0));
constant c_out_tstrb_tkeep_length: integer := integer(ceil(real(c_data_out_width)/8.0));
signal data_to_log10_axis   : t_axi_s_c_to_w(tdata(g_input_width-1 downto 0),tstrb(c_in_tstrb_tkeep_length-1 downto 0),tkeep(c_in_tstrb_tkeep_length-1 downto 0),tid(0 downto 0),tuser(7 downto 0),tdest(0 downto 0));
signal log10_axis           : t_axi_s_w_to_c;
signal controller_in        : t_axi_s_w_to_c;
signal controller_out       : t_axi_s_c_to_w(tdata(c_data_out_width-1 downto 0),tstrb(c_out_tstrb_tkeep_length-1 downto 0),tkeep(c_out_tstrb_tkeep_length-1 downto 0),tid(0 downto 0),tuser(7 downto 0),tdest(0 downto 0));
signal error                : std_logic_vector(2 downto 0);

procedure checker_proc (
  signal queue      : inout queue_t; 
  constant ident    : string;
  signal dataI      : in ufixed(f_log2_ceil(g_input_width)+2 downto (-g_out_fractional_bits));
  signal data_valid : in std_logic ;
  signal data_pipe  : in std_logic_vector(7 downto 0)
  ) is
variable randunsigned     : unsigned(g_input_width-1 downto 0);
variable log10_float        : real;
variable float_temp         : real;
variable log10_fixed        : ufixed(f_log2_ceil(g_input_width)+2 downto (-g_out_fractional_bits));
variable pipe_test          : std_logic_vector(7 downto 0);
begin
  -- This is Designed to be ran in a clocked process
  if data_valid='1' then
    randunsigned    := pop(queue);
    pipe_test       := pop(queue);
    -- There's probably a better way to do this, but apparently you can't cast an unsigned as a real directly, and going through Integer will limit our bit width
    --report "randunsigned = 0x" & to_hstring(randunsigned) severity note;
    float_temp      := 0.0;
    for bit_idx in 0 to randunsigned'left loop
      if randunsigned(bit_idx)='1' then
        float_temp    := float_temp + 2.0**real(bit_idx);
      end if;
    end loop;
    --report "float temp = " & real'image(float_temp) severity note;
    -- Implement a log10 block with real
    if randunsigned=0 then
      log10_float   := 0.0; -- technically log10(0) is undefined.  But we treat it as 0.0
    else
      log10_float     := real(g_output_multiply) * log10(float_temp);
    end if;
    --report "float log10 = " & real'image(log10_float) severity note;
    log10_fixed     := to_ufixed(log10_float,log10_fixed);
    --report "fixed log10 = 0x" & to_hstring(log10_fixed) severity note;

    if to_real(dataI)>=(log10_float-(4.0/(2.0**g_out_fractional_bits))) and dataI<=(log10_float+(4.0/(2.0**g_out_fractional_bits))) then
      --report "I data correct.  Expected 0x" & to_hstring(log10_fixed) & "+/- 4 Received 0x" & to_hstring(dataI) severity note;
      null;
    else
        check(false,ident & ": I data incorrect.  Expected 0x" & to_hstring(log10_fixed) & "+/- 4 Received 0x" & to_hstring(dataI));
    end if;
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


uut : entity siriushdl.math_log10_1_0
  generic map(
    g_input_width         => g_input_width,
    g_out_fractional_bits => g_out_fractional_bits,
    g_residual_bits       => g_residual_bits,
    g_output_multiply     => g_output_multiply,
    g_pipe_width          => 8
  )
  port map(
    i_clk        => clkA,
    i_data       => dataI,
    i_data_valid => datavalid,
    i_pipe       => pipe_test,
    o_data       => dout,
    o_data_valid => dout_valid,
    o_pipe       => dout_pipe
  );


data_to_log10_axis.tvalid <= datavalid;
data_to_log10_axis.tuser  <= pipe_test;
data_to_log10_axis.tdata  <= std_logic_vector(dataI);
data_to_log10_axis.tlast  <= '0'; -- We don't check Tlast/Tstart for simplicity
data_to_log10_axis.tkeep  <= (others => '1');
data_to_log10_axis.tstrb  <= (others => '1');
controller_in.tready <= '1';
uut_axis : entity siriushdl.math_log10_axis_1_0
  generic map(
    g_use_tid             => false,
    g_use_tuser           => true,
    g_use_tdest           => false,
    g_use_axi_buffer      => true,
    g_tstart_exists       => false,
    g_validate_tvalid     => true,
    g_out_fractional_bits => g_out_fractional_bits,
    g_residual_bits       => g_residual_bits,
    g_output_multiply     => g_output_multiply
  )
  port map(
    i_clk             => clkA,
    i_reset           => reset,
    i_worker_axis     => data_to_log10_axis,
    o_worker_axis     => log10_axis,
    o_controller_axis => controller_out,
    i_controller_axis => controller_in,
    o_data_fifo_ovf   => error(0),
    o_out_fifo_ovf    => error(1),
    o_data_fifo_uf    => error(2)
  );
dout_axis       <= to_ufixed(controller_out.tdata,dout_axis'left,dout_axis'right);
dout_axis_valid <= controller_out.tvalid;
dout_axis_pipe  <= controller_out.tuser;

main : process
    variable rnd : RandomPType;
    variable randunsigned : unsigned(dataI'length-1 downto 0);
    variable randpipe     : std_logic_vector(7 downto 0);
    variable rand_delayslv: std_logic_vector(4 downto 0);
    variable rand_delay   : integer;
  begin
    
    test_runner_setup(runner, runner_cfg);
    while test_suite loop
      rnd.InitSeed(rnd'instance_name);
      test_done               <= '0';
      datavalid               <= '0';
      dataI                   <= (others => '0');
      reset                   <= '1';
      wait for 1 us;
      reset                   <= '0';
      if run("log10_test") then
        wait until clkA'event and clkA='1';
        -- push some special cases in first 0
        randunsigned                              := (others => '0');
        randpipe                                  := (others => '1');
        push(dqueue,randunsigned);
        push(dqueue,randpipe);
        push(dqueue_axis,randunsigned);
        push(dqueue_axis,randpipe);
        datavalid                                 <= '1';
        dataI                                     <= randunsigned;
        pipe_test                                 <= randpipe;
        wait until clkA'event and clkA='1';
        -- push some special cases then max value
        randunsigned                              := (others => '1');
        randpipe                                  := x"5A";
        push(dqueue,randunsigned);
        push(dqueue,randpipe);
        push(dqueue_axis,randunsigned);
        push(dqueue_axis,randpipe);
        datavalid                                 <= '1';
        dataI                                     <= randunsigned;
        pipe_test                                 <= randpipe;
        wait until clkA'event and clkA='1';
        -- now push in a walking 1 pattern
        for didx in 0 to dataI'left loop
          randunsigned                            := (others => '0');
          randunsigned(didx)                      := '1';
          randpipe                                := std_logic_vector(to_unsigned(didx,8));
          push(dqueue,randunsigned);
          push(dqueue,randpipe);
          push(dqueue_axis,randunsigned);
          push(dqueue_axis,randpipe);
          datavalid                                 <= '1';
          dataI                                     <= randunsigned;
          pipe_test                                 <= randpipe;
          wait until clkA'event and clkA='1';          
        end loop;
        -- now push in a walking 1 pattern with the first "fractional" bit '1' as well.
        for didx in 1 to dataI'left loop
          randunsigned                            := (others => '0');
          randunsigned(didx)                      := '1';
          randunsigned(didx-1)                    := '1';
          randpipe                                := std_logic_vector(to_unsigned(didx+128,8));
          push(dqueue,randunsigned);
          push(dqueue,randpipe);
          push(dqueue_axis,randunsigned);
          push(dqueue_axis,randpipe);
          datavalid                                 <= '1';
          dataI                                     <= randunsigned;
          pipe_test                                 <= randpipe;
          wait until clkA'event and clkA='1';          
        end loop;
        datavalid                                 <= '0';
        wait until clkA'event and clkA='1';  
        wait until clkA'event and clkA='1';  
        wait until clkA'event and clkA='1';  
        wait until clkA'event and clkA='1';  
        wait until clkA'event and clkA='1';  
        wait until clkA'event and clkA='1';  
        

        for idx in 0 to g_number_random_checks-1 loop
          randunsigned                            := unsigned(rnd.RandSlv(randunsigned'length));
          randpipe                                := rnd.RandSlv(randpipe'length);
          rand_delayslv                           := rnd.RandSlv(rand_delayslv'length);
          push(dqueue,randunsigned);  -- Push AI and BI
          -- Push the expected Pipe Value
          pipe_test                               <= randpipe;
          dataI                                   <= randunsigned;
          push(dqueue,randpipe);
          push(dqueue_axis,randunsigned);
          push(dqueue_axis,randpipe);

          --report "Added Data #" & integer'image(idx) & " Queue Length Bytes " & integer'image(length(dqueue)) severity note;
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
        if is_empty(dqueue) and is_empty(dqueue_axis) then
          report "Queues Emptied as Expected" severity note;
        end if;
        check(is_empty(dqueue),"Queue did not Empty not all data processed!");
        check(is_empty(dqueue_axis),"AXI Queue did not Empty not all data processed!");
      end if;
    end loop;       
    test_runner_cleanup(runner); -- Simulation ends here
    wait;
  end process main;

check_data : process (clkA)
begin
  if rising_edge(clkA) then
    if reset='0' then
      checker_proc(dqueue,"Log10",dout,dout_valid,dout_pipe);
    end if;
  end if;
end process;
check_data_axis : process (clkA)
begin
  if rising_edge(clkA) then
    if reset='0' then
      checker_proc(dqueue_axis,"Log10 AXIS",dout_axis,dout_axis_valid,dout_axis_pipe);
    end if;
  end if;
end process;
error_check : process(clkA)
begin
  if rising_edge(clkA) then
    if reset='0' then
      check(unsigned(error)=0, "Fifo error has occuered");
      check(log10_axis.tready='1', "This testbench does not support Tready and it's being driven low");
    end if;
  end if;
end process error_check;

end architecture tb_math_log10_1_0_arch;
