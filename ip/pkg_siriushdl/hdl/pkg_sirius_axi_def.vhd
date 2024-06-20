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
    type t_axi_mm_full_c_to_w is record
    -- while the clock/reset typically does come from the controller
    -- they are not included in the record
        awvalid : std_logic;
        awaddr  : unsigned;
        awid    : unsigned;
        awprot  : std_logic_vector(2 downto 0);
        awlen   : unsigned(7 downto 0);
        awsize  : unsigned(2 downto 0);
        awburst : std_logic_vector(1 downto 0);
        awlock  : std_logic;
        awcache : std_logic_vector(3 downto 0);
        awqos   : std_logic_vector(3 downto 0);

        wvalid  : std_logic;
        wdata   : std_logic_vector;
        wstrb   : std_logic_vector;
        wlast   : std_logic;

        bready  : std_logic;

            
        arvalid : std_logic;
        araddr  : unsigned;
        arid    : unsigned;
        arlen   : unsigned(7 downto 0);
        arsize  : unsigned(2 downto 0);
        arburst : std_logic_vector(1 downto 0);
        arlock  : std_logic;
        arcache : std_logic_vector(3 downto 0);
        arprot  : std_logic_vector(2 downto 0);
        arqos   : std_logic_vector(3 downto 0);

        rready  : std_logic;
    end record t_axi_mm_full_c_to_w;
    constant c_t_axi_mm_full_c_to_w_init : t_axi_mm_full_c_to_w := (awvalid => '0',
                                                                    awaddr=>(others => '0'),
                                                                    awid=>(others => '0'),
                                                                    awprot=>"000",
                                                                    awlen=>(others => '0'),
                                                                    awsize=>"000",
                                                                    awburst=>"00",
                                                                    awlock => '0',
                                                                    awcache=>"0000",
                                                                    awqos=>"0000",
                                                                    wvalid=> '0',
                                                                    wdata=>(others => '0'),
                                                                    wstrb=>(others => '0'),
                                                                    wlast=> '0',
                                                                    bready=>'0',
                                                                    arvalid=>'0',
                                                                    araddr=>(others => '0'),
                                                                    arid=>(others => '0'),
                                                                    arlen=> x"00",
                                                                    arsize=> "000",
                                                                    arburst=> "00",
                                                                    arlock => '0',
                                                                    arcache => "0000",
                                                                    arprot=>"000",
                                                                    arqos => "0000",
                                                                    rready=>'0');

    -- This is driven by the 'w'orker block
    -- Typically this would be a block that implements an AXI Register/Memory
    type t_axi_mm_full_w_to_c is record
        awready : std_logic;
        wready  : std_logic;

        bvalid  : std_logic;
        bresp   : std_logic_vector(1 downto 0);
        bid     : unsigned;

        arready : std_logic;

        rvalid  : std_logic;
        rdata   : std_logic_vector;
        rid     : unsigned;
        rresp   : std_logic_vector(1 downto 0);
        rlast   : std_logic;
    end record t_axi_mm_full_w_to_c;
    constant c_t_axi_mm_full_w_to_c_init : t_axi_mm_full_w_to_c := (    awready => '0',
                                                                        wready=>'0',
                                                                        bvalid=>'0',
                                                                        bresp=>"00",
                                                                        bid => (others => '0'),
                                                                        arready=>'0',
                                                                        rvalid=>'0',
                                                                        rdata=>(others => '0'),
                                                                        rid => (others => '0'),
                                                                        rresp=>"00",
                                                                        rlast => '0');

    type t_array_axi_mm_full_c_to_w is array(natural range <>)    of t_axi_mm_full_c_to_w;
    type t_array_axi_mm_full_w_to_c is array(natural range <>)    of t_axi_mm_full_w_to_c;


    -- This is driven 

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
    constant c_t_axi_mm_lite32_c_to_w_init : t_axi_mm_lite32_c_to_w := (awvalid => '0',awaddr=>(others => '0'),awprot=>"000",wvalid=> '0',wdata=>(others => '0'),wstrb=>(others => '0'),bready=>'0',arvalid=>'0',araddr=>(others => '0'),arprot=>"000",rready=>'0');
    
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
    constant c_t_axi_mm_lite32_w_to_c_init : t_axi_mm_lite32_w_to_c := (awready => '0',wready=>'0',bvalid=>'0',bresp=>"00",arready=>'0',rvalid=>'0',rdata=>(others => '0'),rresp=>"00");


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
    type t_array_axi_mm_lite32_c_to_w is array(natural range <>)    of t_axi_mm_lite32_c_to_w;
    type t_array_axi_mm_lite32_w_to_c is array(natural range <>)    of t_axi_mm_lite32_w_to_c;
end package pkg_sirius_axi_def;

