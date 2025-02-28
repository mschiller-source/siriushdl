--------------------------------------------------------------------------------
--
-- Unit name:   pkg_sirius_avl_def
-- Created by: Matthew Schiller
-- Created on: December 12, 2022
-- Description: Package incorporating type definiitions and functions for the SiriusHDL Library
-- This package should be included in most blocks in the library as well as in higher level
-- Designs that use the SiriusHDL library

--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
--
--
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library siriushdl;
use siriushdl.pkg_sirius_def;

package pkg_sirius_avl_def is
    -- This is driven 

    -- This is driven by the 'c'ontroller block
    -- Typically this would be a block that is either a CPU or a block upstream in Memory addressing
    type t_avl_mm_c_to_w is record
    -- while the clock/reset typically does come from the controller
    -- they are not included in the record
        address     : unsigned(31 downto 0);
        writedata   : std_logic_vector(31 downto 0);
        byteenable  : std_logic_vector(3 downto 0);
        avl_read    : std_logic;
        avl_write   : std_logic;
    end record t_avl_mm_c_to_w;
    constant c_t_avl_mm_c_to_w_init : t_avl_mm_c_to_w := (address=>(others => '0'),writedata=>(others => '0'),byteenable=>(others => '0'),avl_read=>'0',avl_write=>'0');
    
    -- This is driven by the 'w'orker block
    -- Typically this would be a block that implements an AXI Register/Memory
    type t_avl_mm_w_to_c is record
        waitrequest     : std_logic;
        readdatavalid   : std_logic;
        readdata        : std_logic_vector(31 downto 0);
    end record t_avl_mm_w_to_c;
    constant c_t_avl_mm_w_to_c_init : t_avl_mm_w_to_c := (waitrequest => '0',readdatavalid=>'0',readdata=>(others => '0'));



    type t_array_avl_mm_c_to_w is array(natural range <>)    of t_avl_mm_c_to_w;
    type t_array_avl_mm_w_to_c is array(natural range <>)    of t_avl_mm_w_to_c;
end package pkg_sirius_avl_def;

