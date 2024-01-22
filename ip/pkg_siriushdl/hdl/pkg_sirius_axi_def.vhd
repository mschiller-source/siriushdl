--------------------------------------------------------------------------------
--
-- Unit name:   pkg_sirius_axi_def
-- Created by: Matthew Schiller
-- Created on: December 12, 2022
-- Description: Package incorporating type definiitions and functions for the SiriusHDL Library
-- This package should be included in most blocks in the library as well as in higher level
-- Designs that use the SiriusHDL library

--------------------------------------------------------------------------------
-- Copyright NRAO 12/12/2022
--------------------------------------------------------------------------------
--
--
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library siriushdl;
use siriushdl.pkg_sirius_def;

package pkg_sirius_axi_def is

    -- This is driven by the 'c'ontroller block
    -- Typically this would be a block that is either a CPU or a block upstream in Memory addressing
    type t_axi_mm_lite32_c_to_w is record
    -- while the clock/reset typically does come from the controller
    -- they are not included in the record
        awvalid : std_logic;
        awaddr  : unsigned(31 downto 0);
        awprot  : std_logic_vector(2 downto 0);
        wvalid  : std_logic;
        wdata   : std_logic_vector(31 downto 0);
        wstrb   : std_logic_vector(3 downto 0);
        bready  : std_logic;
        arvalid : std_logic;
        araddr  : unsigned(31 downto 0);
        arprot  : std_logic_vector(2 downto 0);
        rready  : std_logic;
    end record t_axi_mm_lite32_c_to_w;
    -- This is driven by the 'w'orker block
    -- Typically this would be a block that implements an AXI Register/Memory
    type t_axi_mm_lite32_w_to_c is record
        awready : std_logic;
        wready  : std_logic;
        bvalid  : std_logic;
        bresp   : std_logic_vector(1 downto 0);
        arready : std_logic;
        rvalid  : std_logic;
        rdata   : std_logic_vector(31 downto 0);
        rresp   : std_logic_vector(1 downto 0); 
    end record t_axi_mm_lite32_w_to_c;

    -- AXI Streaming Records
    type t_axi_s_c_to_w is record
        tvalid  : std_logic;
        tdata   : std_logic_vector;
        tstrb   : std_logic_vector;
        tkeep   : std_logic_vector;
        tstart  : std_logic;
        tlast   : std_logic;
        tid     : std_logic_vector;
        tdest   : std_logic_vector;
        tuser   : std_logic_vector;
    end record t_axi_s_c_to_w;
    type t_axi_s_w_to_c is record
        tready  : std_logic;
    end record;

    type t_array_axi_s_c_to_w is array(natural range <>)    of t_axi_s_c_to_w;
    type t_array_axi_s_w_to_c is array(natural range <>)    of t_axi_s_w_to_c;
end package pkg_sirius_axi_def;

