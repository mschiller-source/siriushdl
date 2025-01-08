--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  math_mult_1_0
-- Created by: Matthew Schiller
-- Created on: October 6, 2023
-- Description: Implements a Real multiplier
-- 
-- Intended for use with Intel AGILEX DSPs in Intel mode and Versal Premium in Xilinx MOde
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------


library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
--library cern_general_cores;
library siriushdl;
use siriushdl.pkg_sirius_def.all;

entity math_mult_1_0 is
  generic (
    g_is_xilinx               : boolean;  -- When true= a Xilinx (versal) is targeted, when false = an Intel AgileX is targeted
    g_inputA_width            : integer range 1 to 18;  -- techncially the agilex and versal ones can be wider than this but I'm deliberately setting the smaller size simplify implementation.
    g_inputB_width            : integer range 1 to 18;  
    g_pipe_width              : natural := 1

    );
  
  port(
    i_clk                     : in  std_logic;
    --i_reset                   : in  std_logic;
    
    i_dataA                   : in  signed(g_inputA_width-1 downto 0);  --aka "a" in (a+bj) * (c+dj)
    i_dataB                   : in  signed(g_inputB_width-1 downto 0);  --aka "c" in (a+bj) * (c+dj)
    i_data_valid              : in  std_logic;  -- when g_use_timemultiplexed_IQ=false this is only pipelined through and does not affect logic.
    i_pipe                    : in  std_logic_vector(g_pipe_width-1 downto 0) := (others => '0');
    
    
    o_data                    : out signed(g_inputA_width+g_inputB_width-1 downto 0);
    o_data_valid              : out std_logic; -- when 0 output is "real" (I) when '1' output is "imag" (Q).  Basically TLAST for each pair.
    o_pipe                    : out std_logic_vector(g_pipe_width-1 downto 0)

  );
end entity math_mult_1_0;

architecture math_mult_1_0_arch of math_mult_1_0 is
begin

versal_generate_gen : if g_is_xilinx generate
  constant c_versal_pipe_delay: integer := 4;
  constant c_versal_max_width : integer := 18;
  signal pipe_d               : slv_array(c_versal_pipe_delay-1 downto 0)(g_pipe_width downto 0);
  signal ar                   : signed(c_versal_max_width-1 downto 0); 
  signal br                   : signed(c_versal_max_width-1 downto 0); 


  signal ar_d                 : signed (c_versal_max_width-1 downto 0) ;
  signal br_d                 : signed (c_versal_max_width-1 downto 0) ;

  signal ar_dd                : signed (c_versal_max_width-1 downto 0) ;
  signal br_dd			      : signed (c_versal_max_width-1 downto 0) ;

  signal mult_in	          : signed (c_versal_max_width+c_versal_max_width-1 downto 0) ;

  signal mult       	      : signed (c_versal_max_width+c_versal_max_width-1 downto 0) ;
  signal pr     			  : signed (c_versal_max_width+c_versal_max_width-1 downto 0) ;

  attribute keep              : string;
  attribute keep of ar        : signal is "true";
  attribute keep of br        : signal is "true";
  begin
    ar                      <= resize(i_dataA,ar'length);
    br                      <= resize(i_dataB,br'length);
    --Inputs are registered AREG=BREG=1
    cmplmult_input_regs_versal : process(i_clk)
    begin
      if i_clk'event and i_clk = '1' then
        pipe_d(0)                         <= i_pipe & i_data_valid;
        pipe_d(pipe_d'length-1 downto 1)  <= pipe_d(pipe_d'length-2 downto 0);
        ar_d                              <= ar; 
        br_d                              <= br; 
      end if;
    end process cmplmult_input_regs_versal;

    --Fully Pipelined ADREG=1
    adder_stage : process(i_clk)
    begin
      if i_clk'event and i_clk = '1' then
        ar_dd                             <= ar_d;
        br_dd                             <= br_d;
      end if;     
    end process adder_stage;


    --Common factor (ar-ai)*bi, shared for calculations of real & imaginary final
    --products
    mult_in                               <= ar_dd * br_dd;


    --Multiplier output is registered MREG=1
    mult_stage : process(i_clk)
    begin
      if i_clk'event and i_clk ='1' then
        mult                              <= mult_in;
      end if;
    end process mult_stage;

    --Complex outputs are registered PREG=1
    outreg : process(i_clk)
    begin
      if i_clk'event and i_clk = '1' then
        pr                                <= mult ;
      end if;
    end process outreg;
    o_data                                <= pr(o_data'length-1 downto 0);
    o_pipe                                <= pipe_d(c_versal_pipe_delay-1)(g_pipe_width downto 1);
    o_data_valid                          <= pipe_d(c_versal_pipe_delay-1)(0);
end generate versal_generate_gen;

agilex_generate_gen : if g_is_xilinx=false generate
  constant c_agilex_pipe_delay: integer := 4;
  constant c_agilex_max_width : integer := 18;
  signal pipe_d               : slv_array(c_agilex_pipe_delay-1 downto 0)(g_pipe_width downto 0);
  signal ar                   : signed(c_agilex_max_width-1 downto 0); 
  signal br                   : signed(c_agilex_max_width-1 downto 0); 


  signal ar_d                 : signed (c_agilex_max_width-1 downto 0) ;
  signal br_d                 : signed (c_agilex_max_width-1 downto 0) ;

  signal ar_dd                : signed (c_agilex_max_width-1 downto 0) ;
  signal br_dd			      : signed (c_agilex_max_width-1 downto 0) ;
  signal ar_ddd               : signed (c_agilex_max_width-1 downto 0) ;
  signal br_ddd			      : signed (c_agilex_max_width-1 downto 0) ;

  signal mult_in	          : signed (c_agilex_max_width+c_agilex_max_width-1 downto 0) ;

  signal pr     			  : signed (c_agilex_max_width+c_agilex_max_width-1 downto 0) ;

  attribute keep              : string;
  attribute keep of ar        : signal is "true";
  attribute keep of br        : signal is "true";
  begin
    ar                      <= resize(i_dataA,ar'length);
    br                      <= resize(i_dataB,br'length);
    --Inputs are registered AREG=BREG=1
    cmplmult_input_regs_versal : process(i_clk)
    begin
      if i_clk'event and i_clk = '1' then
        pipe_d(0)                         <= i_pipe & i_data_valid;
        pipe_d(pipe_d'length-1 downto 1)  <= pipe_d(pipe_d'length-2 downto 0);
        ar_d                              <= ar; 
        br_d                              <= br; 
      end if;
    end process cmplmult_input_regs_versal;

    --Fully Pipelined ADREG=1
    adder_stage12 : process(i_clk)
    begin
      if i_clk'event and i_clk = '1' then
        ar_dd                             <= ar_d;
        br_dd                             <= br_d;
        ar_ddd                            <= ar_dd;
        br_ddd                            <= br_dd;
      end if;     
    end process adder_stage12;


    --Common factor (ar-ai)*bi, shared for calculations of real & imaginary final
    --products
    mult_in                               <= ar_ddd * br_ddd;


    --Multiplier output is registered MREG=1
    mult_stage : process(i_clk)
    begin
      if i_clk'event and i_clk ='1' then
        pr                              <= mult_in;
      end if;
    end process mult_stage;


    o_data                                <= pr(o_data'length-1 downto 0);
    o_pipe                                <= pipe_d(c_agilex_pipe_delay-1)(g_pipe_width downto 1);
    o_data_valid                          <= pipe_d(c_agilex_pipe_delay-1)(0);
end generate agilex_generate_gen;

end architecture math_mult_1_0_arch;
