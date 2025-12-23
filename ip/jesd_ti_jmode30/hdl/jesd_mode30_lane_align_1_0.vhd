-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:   jesd_mode30_lane_align_1_0
-- Created by: Matthew Schiller
-- Created on: May 17, 2024
-- Description: Looks for lane alignment for 66/64 JESD204C data operating in CRC12 mode
-- For each lane:
--    a) Search for the Sync Header pattern
--    b) Once Sync Header is found, search for the frame and EoEMB signals and acheieve Extended Multi-Block sync
--
-- Wait for All lanes to acheive SH and EMB Sync
-- Once all lanes achieve EMB sync, wait for a sys ref pulse
-- Begin Writing into output fifo at the next EMB boundary
-- Output data is AXI Streaming, with TUSER including the MultiBlock and ExMulti-Block "start" bit

-- State machines /counters will monitor sync and indicate if sync is lost
--
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library cern_general_cores;
library siriushdl;
use siriushdl.pkg_sirius_def.all;

entity jesd_mode30_lane_align_1_0 is
  generic (
    g_lanes                   : integer := 8;
    g_lane_fifo_size          : integer := 1024;
    g_start_margin            : integer := 24;
    g_error_margin            : integer := 8;
    g_sh_lock_threshold       : integer := 64;
    g_sh_unlock_threshold     : integer := 16
    );
  
  port(
    i_clk                     : in  std_logic;
    i_reset                   : in  std_logic;

    i_data_from_phy           : in  std_logic_vector((32*g_lanes)-1 downto 0); -- This assumes that the higher level parses the 80 bit inteferace to the actual Intel PHY into the 32 bit interface we plan to require
    i_data_from_phy_valid     : in  std_logic_vector(g_lanes-1 downto 0);
    i_reset_err_reset_phy     : in  std_logic;


    

    

    o_lane_lock_status        : out std_logic_vector(g_lanes-1 downto 0);  -- '1' = lane locked, '0' lane not locked
    o_multiframe_lock         : out std_logic_vector(g_lanes-1 downto 0);
    o_frame_bit_error         : out std_logic_vector(g_lanes-1 downto 0); -- '1' = error finding multiblock sync, '0' = no error
    o_frame_crc_error         : out std_logic_vector(g_lanes-1 downto 0);

    o_lane_fifo_count         : out unsigned_array(g_lanes-1 downto 0)(f_log2_ceil(g_lane_fifo_size) downto 0);
    o_lane_fifo_overflow      : out std_logic_vector(g_lanes-1 downto 0);
    
   
    



    -- JESD Frame Clock Signals
    i_j204_rx_clk             : in  std_logic;             -- 200MHz "Frame" Clock (8GSPS) or 175MHz (7GSPS)
    i_j204_rx_clk_reset       : in  std_logic;
    o_frame_data              : out slv_array(g_lanes-1 downto 0)(63 downto 0);
    o_frame_start             : out std_logic;
    o_frame_end               : out std_logic;
    o_frame_data_valid        : out std_logic;
    o_link_ready              : out std_logic; -- single signal to indicate link is operating normally.

    i_enable_jesd             : in  std_logic;
    i_bit_rev_ctl             : in  std_logic;
    i_bit_rev_crc             : in  std_logic;
    i_sys_ref                 : in  std_logic;

    i_sys_ref_delay           : in unsigned(15 downto 0);

    o_lane_alignment_error    : out std_logic;
    o_jesd_fifo_error         : out std_logic;
    o_lane_fifo_underflow     : out std_logic_vector(g_lanes-1 downto 0)
    
  );
end entity jesd_mode30_lane_align_1_0;


architecture jesd_mode30_lane_align_1_0_arch of jesd_mode30_lane_align_1_0 is
type t_sh_sync_state is (sh_init, sh_hunt, sh_lock);
signal sh_lock_status             : std_logic_vector(g_lanes-1 downto 0);
signal force_sh_resync            : unsigned(g_lanes-1 downto 0);
signal frame_bit_error            : std_logic_vector(g_lanes-1 downto 0);
signal multi_block_lock           : std_logic_vector(g_lanes-1 downto 0);
signal frame_crc_error            : std_logic_vector(g_lanes-1 downto 0);


signal lane_fifo_rden             : std_logic;
signal lane_fifo_rd_data          : slv_array(g_lanes-1 downto 0)(66 downto 0);
signal lane_fifo_rd_data_valid    : std_logic_vector(g_lanes-1 downto 0);
signal fifo_reset                 : std_logic;
signal jesd_enable                : std_logic_vector(7 downto 0);
signal sys_ref_delay              : unsigned(15 downto 0);
signal sys_ref                    : std_logic;
signal sys_ref_d1                 : std_logic;
signal sys_ref_cnt                : unsigned(15 downto 0);
signal lane_fifo_almost_empty     : std_logic_vector(g_lanes-1 downto 0);
type t_jesd_lane_read_state  is (idle,wait_for_sysref,lanerun, jesd_lane_error);
signal jesd_lane_read_state       : t_jesd_lane_read_state;
signal lane_alignment_error       : std_logic;
signal fifo_reset_i_clk        : std_logic;
signal jesd_enable_i_clk       : std_logic;
signal lane_fifo_rd_data_valid_d  : std_logic_vector(7 downto 0);
signal jesd_reset                 : std_logic;
--signal jesd_reset_p1              : std_logic;
signal jesd_reset_p2              : std_logic;
signal reset_err_reset_phy        : std_logic;
signal bit_rev_ctl_phy_clk        : std_logic;
signal bit_rev_crc_phyclk         : std_logic;
signal inv_lane                   : std_logic_vector(g_lanes-1 downto 0);
signal lane_fifo_cnt              : unsigned_array(g_lanes-1 downto 0)(f_log2_ceil(g_lane_fifo_size) downto 0);
signal data_running_low           : std_logic_vector(g_lanes-1 downto 0);
signal data_running_low_d1        : std_logic;
begin

assert g_lane_fifo_size>g_error_margin report "Jesd Lane fifo too small" severity failure;
assert g_lane_fifo_size>g_start_margin report "Jesd lane fifo too small" severity failure;
assert g_start_margin>(g_error_margin+8) report "Jesd lane fifo start margin too small" severity failure;


o_frame_bit_error   <= frame_bit_error;
o_lane_lock_status  <= sh_lock_status;
o_multiframe_lock   <= multi_block_lock;
o_frame_crc_error   <= frame_crc_error;

  jesd_reset_gen_proc : process(i_clk)
  begin
    if rising_edge(i_clk) then
      reset_err_reset_phy <= i_reset_err_reset_phy;
      --jesd_reset_p1 <= jesd_reset_p2;
      --jesd_reset    <= jesd_reset_p1;
    end if;
  end process jesd_reset_gen_proc;

jesd_reset_p2 <= i_reset or not(jesd_enable_i_clk);
sync_reset_inst : entity cern_general_cores.gc_sync_register
  generic map(
    g_no_timing => true,
    g_width     => 1
  )
  port map(
    clk_i     => i_clk,
    rst_n_a_i => '1',
    d_i(0)    => jesd_reset_p2,
    q_o(0)    => jesd_reset
  );


sh_sync_gen : for laneidx in 0 to (g_lanes-1) generate
signal sh_sync_state              : t_sh_sync_state := sh_init;
signal lane_data_from_phy         : std_logic_vector(65 downto 0);
signal lane_data_from_phy_p1      : std_logic_vector(65 downto 0);
signal lane_data_from_phy_valid   : std_logic;
signal lane_data_from_phy_valid_p1: std_logic;
signal lane_data_from_phy_valid_d1: std_logic;
signal lane_data_from_phy_valid_d2: std_logic;
signal lane_data_from_phy_valid_d3: std_logic;


signal lane_data_sh_shifted       : std_logic_vector(65 downto 0);
signal lane_data_sh_shifted_valid : std_logic;
--signal frame_bits                 : std_logic_vector(31 downto 0);
--signal frame_bit_error32          : unsigned(31 downto 0);
signal framed_lane_data           : std_logic_vector(63 downto 0);
signal framed_lane_data_en        : std_logic;
signal framed_lane_data_crc       : std_logic_vector(11 downto 0); -- valid at end of frame.
signal frame_lane_data_end        : std_logic;
signal frame_lane_data_start      : std_logic;

signal unscrambled_data           : std_logic_vector(63 downto 0);
signal unscrambled_data_valid     : std_logic;
signal unscrambled_data_start     : std_logic;
signal unscrambled_data_end       : std_logic;
signal unscrambled_lane_ready     : std_logic;

signal frame_crc_to_check         : std_logic_vector(11 downto 0);
signal frame_crc_calc_valid       : std_logic;

signal lane_fifo_data             : std_logic_vector(66 downto 0);
signal lane_fifo_wren             : std_logic;
signal data_from_phy              : std_logic_vector(31 downto 0);
signal data_from_phy_valid        : std_logic;



begin




  -- Because the input is 32-bit wide / lane, but the frame structure bits are on 66 bit boundaries for simplicity we're going to first convert to a 66 bit word size with a custom word packer
  packer32_to_66_proc : process(i_clk)
  variable next_bit_to_write  : integer range 0 to 65;
  variable residual_bits      : integer range 0 to 32;
  variable residual_data      : std_logic_vector(31 downto 0);
  variable lane_parsed_data   : std_logic_vector(31 downto 0);
  begin
    if rising_edge(i_clk) then
      if bit_rev_ctl_phy_clk='1' then -- set this default to the value needed for Intel PHY's
        data_from_phy                                                         <= i_data_from_phy((laneidx*32)+31 downto laneidx*32);
      else
        for bitidx in 0 to 31 loop
          data_from_phy(bitidx)                                               <= i_data_from_phy((laneidx*32)+(31-bitidx));
        end loop;
      end if;
      data_from_phy_valid                                                     <= and(i_data_from_phy_valid); -- this is not going to work if the lanes aren't all valid at the same time, so clock must not be at higher speed than absolute minimum eg 412.5 for 13200
      lane_parsed_data                                                        := data_from_phy;
      lane_data_from_phy_valid_p1                                             <= '0';
      if data_from_phy_valid='1' then
        if residual_bits>0 then -- first deal with residual bits which should always need to go in the top of word, because this should only happen right after a valid output word
          lane_data_from_phy_p1(65 downto (66-residual_bits))                 <= residual_data(residual_bits-1 downto 0);
          next_bit_to_write                                                   := next_bit_to_write-residual_bits;
          residual_bits                                                       := 0;
        end if;
        if next_bit_to_write<32 then -- we definitely got to fill out the word this clock
          lane_data_from_phy_valid_p1                                         <= '1';
        end if;                          
        if next_bit_to_write>31 then 
          -- there's enough room for the entire input word in the lane data vector
          lane_data_from_phy_p1(next_bit_to_write downto next_bit_to_write-31)   <= lane_parsed_data(31 downto 0);
          next_bit_to_write                                                   := next_bit_to_write - 32;  
        elsif next_bit_to_write=31 then
          -- we have just enough new data
          lane_data_from_phy_p1(next_bit_to_write downto next_bit_to_write-31)   <= lane_parsed_data(31 downto 0);
          next_bit_to_write := 65;
          residual_bits     := 0;
        else
          -- we will have residual bits.
          lane_data_from_phy_p1(next_bit_to_write downto 0)                      <= lane_parsed_data(31 downto 31-next_bit_to_write);
          residual_bits                                                       := 31-next_bit_to_write;
          residual_data(residual_bits-1 downto 0)                             := lane_parsed_data(residual_bits-1 downto 0);
          next_bit_to_write                                                   := 65;
        end if;

      end if;
      lane_data_from_phy                                                      <= lane_data_from_phy_p1;
      lane_data_from_phy_valid                                                <= lane_data_from_phy_valid_p1;
      if jesd_reset='1' then
        --lane_data_from_phy                                                    <= (others => '0');
        lane_data_from_phy_valid                                              <= '0';
        next_bit_to_write                                                     := 65;
        residual_bits                                                         := 0;
      end if;
    end if;
  end process packer32_to_66_proc;    

  -- The primary task of the SH_sync_proc is to find syncbit alignment
  -- the sync header bits are the first two bits of each 66 bit word.
  -- BUT we don't know where they are right now.
  -- only after we find them can we shift the data such that the SH sync is in-fact in the upper 2 bits of the 66 word
  -- Once we know that, the remaining 64-bits will be scrambled data bits.
  -- Since the sync pattern is 2 bits wide (either "10" or "01") we'll need to accomendate the case
  -- where half the pattern is in bit 0 and half is in bit65 which is a bit of a pain.
  sh_sync_proc : process (i_clk)
  variable sh_hunt_curbit : integer range 0 to 65  := 65;
  variable sync_count     : integer range 0 to (g_sh_lock_threshold)  := 0;
  variable error_count    : integer range 0 to (g_sh_unlock_threshold) := 0;
  variable captured_bit   : std_logic := '0';
  variable first_capture  : std_logic := '0';
  variable bitshift_residual : std_logic_vector(65 downto 0);

  begin
    if rising_edge(i_clk) then
      
      
      -- this mux is currently 66 bits wide.  That might be too much for one cycle and need to be optimised.
      if sh_hunt_curbit=65 then
        lane_data_sh_shifted                  <= bitshift_residual;
      else
        lane_data_sh_shifted                  <= bitshift_residual(sh_hunt_curbit downto 0) & lane_data_from_phy(65 downto sh_hunt_curbit+1);
      end if;
      
      lane_data_sh_shifted_valid              <= lane_data_from_phy_valid and sh_lock_status(laneidx);
      if lane_data_from_phy_valid='1' then
        force_sh_resync(laneidx)              <= '0';
        bitshift_residual                     := lane_data_from_phy;
        case sh_sync_state is
          when sh_init =>
            error_count                       := 0;
            if sh_hunt_curbit=0 then
              if first_capture='0' then
                if (captured_bit /= lane_data_from_phy(65)) then -- captured_bit is bit 0 from the PREVIOUS word.
                  sh_sync_state               <= sh_hunt;
                  sync_count                  := 1;
                else
                  -- this bit compare was not as expected, keep searching bits from the top of the 66bit word.
                  first_capture               := '1';
                  sh_hunt_curbit              := 65;                 
                end if;
              end if;
              captured_bit                    := lane_data_from_phy(0);
              first_capture                 := '0';
            else
              -- we don't need to do anything "weird" just compare the two bits
              if lane_data_from_phy(sh_hunt_curbit) /= lane_data_from_phy(sh_hunt_curbit-1) then
                sh_sync_state                 <= sh_hunt;
                sync_count                    := 1;
              else
                -- if a possible sync word isn't found here, than look at the next bit pair.
                sh_hunt_curbit                := sh_hunt_curbit-1;
              end if;
            end if;
          when sh_hunt =>
            -- in the hunt state we look to verify that we can get 64 correct sync headers in a row
            -- if we acheieve this then we have sync and can move on
            -- we still have to do weird stuff if sh_hunt_curbit=0, but captured_bit should already be up2date.

            if sh_hunt_curbit=0 then
              if (captured_bit /= lane_data_from_phy(65)) then
                if sync_count=g_sh_lock_threshold then
                  sh_sync_state               <= sh_lock;
                  sh_lock_status(laneidx)     <= '1';
                else
                  sync_count                  := sync_count + 1;
                end if;
              else
                --invalid sync => go back to init and start searching again.
                sh_hunt_curbit                := 65;
                sh_sync_state                 <= sh_init;
              end if;
              captured_bit                    := lane_data_from_phy(0);
            else
              if (lane_data_from_phy(sh_hunt_curbit) /= lane_data_from_phy(sh_hunt_curbit-1)) then
                if sync_count=g_sh_lock_threshold then
                  sh_sync_state               <= sh_lock;
                  sh_lock_status(laneidx)     <= '1';
                else
                  sync_count                  := sync_count + 1;
                end if;
              else
                sh_hunt_curbit                := sh_hunt_curbit-1;
                sh_sync_state                 <= sh_init;
              end if;
            end if;
          when sh_lock =>
            if sh_hunt_curbit=0 then
              if (captured_bit = lane_data_from_phy(65)) then
                if error_count=g_sh_unlock_threshold then
                  force_sh_resync(laneidx)    <= '1';
                  sh_lock_status(laneidx)     <= '0';
                else
                  error_count                := error_count + 1;
                end if;
              end if;
              captured_bit                    := lane_data_from_phy(0);
            else
              if lane_data_from_phy(sh_hunt_curbit) = lane_data_from_phy(sh_hunt_curbit-1) then
                if error_count=g_sh_unlock_threshold then
                  force_sh_resync(laneidx)    <= '1';
                  sh_lock_status(laneidx)     <= '0';
                else
                  error_count                := error_count + 1;
                end if;
              end if;
            end if;
            
            if force_sh_resync>0 then
              -- sync has been lost on a lane we're done!
              if sh_hunt_curbit=0 then
                sh_hunt_curbit                := 65;
              else
                sh_hunt_curbit                := sh_hunt_curbit-1;
              end if;
              sh_sync_state                   <= sh_init;
              sh_lock_status(laneidx)         <= '0';
            end if;
        end case;
      end if;
      if reset_err_reset_phy='1' then
        error_count                           := 0;
      end if;

      lane_data_from_phy_valid_d1       <= lane_data_from_phy_valid;
      lane_data_from_phy_valid_d2       <= lane_data_from_phy_valid_d1;
      lane_data_from_phy_valid_d3       <= lane_data_from_phy_valid_d2;
      -- something is VERY wrong if we haven't gotten data for 4 clocks!
      if lane_data_from_phy_valid='0' and lane_data_from_phy_valid_d1='0' and lane_data_from_phy_valid_d2='0' and lane_data_from_phy_valid_d3='0' then
        force_sh_resync(laneidx)        <= '1';
        sh_lock_status(laneidx)         <= '0';
      end if;

      if jesd_reset='1' then
        sh_lock_status(laneidx)             <= '0';
        force_sh_resync(laneidx)            <= '0';
        sh_sync_state                       <= sh_init;
        sh_hunt_curbit                      := 65;
        lane_data_sh_shifted_valid          <= '0';


      end if;
    end if;
  end process sh_sync_proc;

  -- At this point lane_data_sh_shifted should be frame aligned
  -- That is the Sync Header bits should be 65 and 64 and be the earliest transmitted bits of each 66 bit word
  -- Our next task is to get Eod of MultiBlock Alignment for each frame
  -- We are going to assume that 
  -- To accomplish that we need to track g_ex_multi_block_length*32 inputs words and decode the
  -- encoded words in bits 65:64
  -- we expect the following pattern where X = don't care, 0="10", 1="01"
  -- At the same time we'll extract the CRC
  -- w0 = CRC11
  -- w1 = CRC10
  -- w2 = CRC9
  -- w3 = '1'
  -- w4 = CRC8
  -- w5 = CRC7
  -- w6 = CRC6
  -- W7 = '1';
  -- w8 = CRC5
  -- W9 = CRC4
  -- W10 = CRC3
  -- W11 = '1'
  -- W12 = CRC2
  -- W13 = CRC1
  -- W14 = CRC0
  -- W15 = '1'
  -- W16 = CMD6
  -- W17 = CMD5
  -- W18 = CMD4
  -- W19 = '1'
  -- W20 = CMD3
  -- W21 = '1'
  -- W22 = EoEMB flag ('1' if last 32 bit rep, '0' when not last 32)
  -- W23 = '1';
  -- W24 = CMD2
  -- W25 = CMD1
  -- W26 = CMD0
  -- W27-W31 = "00001"
  --
  -- Because the TI ADC does not use CMD Bits, we will assume they are zero as per section 7.3.9.5.3.1 of the ADC12DJ5200RF datasheet
  -- JMODE 30 also assumes that EoEMV is always '1' because there extended multiframe size is the same as the multiframe size in JMODE30
  -- Therefore we parse a 32-bit word and search for this pattern:
  -- kkk1_kkk1_kkk1_kkk1_0001_0111_0000_0001
-- Where k are bits of the CRC to be extracted for possible eventual verification.

  crc_frame_sync : process (i_clk)
  variable temp_bit       : std_logic;
  variable frame_counter  : integer range 0 to 32;
  variable lock_shift_reg : std_logic_vector(7 downto 0);
  variable latched_crc    : std_logic_vector(11 downto 0);
  variable frame_bits     : std_logic_vector(31 downto 0);
  begin
    if rising_edge(i_clk) then
      framed_lane_data_en                 <= lane_data_sh_shifted_valid;
      if inv_lane(laneidx)='1' then
        framed_lane_data                  <= not lane_data_sh_shifted(63 downto 0);
      else
        framed_lane_data                  <= lane_data_sh_shifted(63 downto 0);
      end if;
      
       
      multi_block_lock(laneidx)           <= and(lock_shift_reg); 
      if lane_data_sh_shifted_valid='1' then
        frame_lane_data_end               <= '0';
        frame_lane_data_start             <= frame_lane_data_end;  
        --frame_bit_error32                 <= frame_bit_error32(30 downto 0) & '0';
        if lane_data_sh_shifted(65 downto 64)= "01" then
          temp_bit                        := '1';
          frame_bit_error(laneidx)        <= '0';
        elsif lane_data_sh_shifted(65 downto 64) = "10" then
          temp_bit                        := '0';
          frame_bit_error(laneidx)        <= '0';
        else
          temp_bit                        := lane_data_sh_shifted(64); -- Trust the low bit
          frame_bit_error(laneidx)        <= sh_lock_status(laneidx); -- trigger an error if we are locked and this happens!
          --frame_bit_error32(0)            <= '1';
        end if;
  
        frame_bits                        := temp_bit & frame_bits(31 downto 1);
        if frame_bits(31 downto 16) = x"7F17" and frame_bits(3)='0' and frame_bits(7)='0' and frame_bits(11)='0' and frame_bits(15)='0' then
          -- it's likely that lane needs to be inverted
          inv_lane(laneidx)               <= '1';
          frame_bits                      := not frame_bits;
        elsif frame_bits(31 downto 16) = x"80E8" and frame_bits(3)='1' and frame_bits(7)='1' and frame_bits(11)='1' and frame_bits(15)='1' then
          inv_lane(laneidx)               <= '0';
        end if;
        -- trust the bits in the frame_bits to initialize the frame counter
        if frame_bits(31 downto 16) = x"80E8" and frame_bits(3)='1' and frame_bits(7)='1' and frame_bits(11)='1' and frame_bits(15)='1' then
          --if frame_bits(28)='1' and frame_bits(24)='1' and frame_bits(20)='1' and frame_bits(16)='1' and frame_bits(15 downto 0)=x"1701" then
          frame_lane_data_end             <= '1';
          framed_lane_data_crc            <= frame_bits(0) & frame_bits(1) & frame_bits(2) & frame_bits(4) & frame_bits(5) & frame_bits(6) & frame_bits(8) & frame_bits(9) & frame_bits(10) & frame_bits(12) & frame_bits(13) & frame_bits(14);
          frame_counter                   := 0; -- force this to zero!
          lock_shift_reg                  := lock_shift_reg(6 downto 0) & sh_lock_status(laneidx);          
        else -- we aren't sync'ed 
          if frame_counter=31 then -- if we get here we're having an error but generate a frame end/start anyway!
            frame_counter                 := 0;
            frame_lane_data_end           <= '1';
            framed_lane_data_crc          <= frame_bits(0) & frame_bits(1) & frame_bits(2) & frame_bits(4) & frame_bits(5) & frame_bits(6) & frame_bits(8) & frame_bits(9) & frame_bits(10) & frame_bits(12) & frame_bits(13) & frame_bits(14);
            frame_bit_error(laneidx)      <= sh_lock_status(laneidx);
            lock_shift_reg                := lock_shift_reg(6 downto 0) & '0';
            multi_block_lock(laneidx)     <= '0';
          else
            -- it's normal to not find the frame bits for cycles 0 to 30, but cycle 31 should find the frame bits again once synced.
            frame_counter                 := frame_counter + 1;
          end if;
        end if;
      end if;

      frame_crc_error(laneidx)            <= '0';
      if frame_lane_data_end='1' and framed_lane_data_en='1' then
        -- we should be able to check the crc!
        if framed_lane_data_crc/=latched_crc then
          frame_crc_error(laneidx)        <= '1';
        end if;
      end if;
        

      if frame_crc_calc_valid='1' then
        latched_crc                       := frame_crc_to_check;
      end if;

      if jesd_reset='1' then
        frame_counter                     := 0;
        frame_bit_error(laneidx)          <= '0';
        frame_lane_data_end               <= '0';
        frame_lane_data_start             <= '0';
        framed_lane_data_en               <= '0';
        lock_shift_reg                    := (others => '0');
        frame_crc_error(laneidx)          <= '0';
      end if;
    end if;
  end process crc_frame_sync;
  
  jesd204_cdc12_check : entity work.jesd204c_crc12_1_0
    port map(
      i_clk             => i_clk,
      i_reset           => jesd_reset,
      i_data            => framed_lane_data,
      i_data_valid      => framed_lane_data_en,
      i_data_start      => frame_lane_data_start,
      i_data_end        => frame_lane_data_end,
      i_bit_rev_crc_in  => bit_rev_crc_phyclk,
      o_frame_crc       => frame_crc_to_check, -- handled above, which should delay checking until the next frame arrives.
      o_frame_crc_valid => frame_crc_calc_valid
    );
  

  jesd204_unscramble : entity work.jesd204c_descrambler64_1_0
    generic map(
      g_meta_bits  => 3
    )
    port map(
      i_clk             => i_clk,
      i_reset           => jesd_reset,
      i_data            => framed_lane_data,
      i_meta_data(0)    => frame_lane_data_start,
      i_meta_data(1)    => frame_lane_data_end,
      i_meta_data(2)    => multi_block_lock(laneidx),
      i_data_valid      => framed_lane_data_en,
      o_data            => unscrambled_data,
      o_data_valid      => unscrambled_data_valid,
      o_meta_data(0)    => unscrambled_data_start,
      o_meta_data(1)    => unscrambled_data_end,
      o_meta_data(2)    => unscrambled_lane_ready
    );

-- The final Step in this module is to place data into fifos.  Writing into the fifos should not start until all lanes are locked and processing
-- once locked we should start writing on the next data start (unscrambled data)
-- on the far side of the fifos, we should read all lanes in lock step starting on a delayed sys_ref edge.

  fifo_write_proc : process (i_clk)
  variable write_enable   : std_logic := '0';
  begin
    if rising_edge(i_clk) then
      lane_fifo_wren      <= write_enable and unscrambled_data_valid;
      lane_fifo_data      <= unscrambled_lane_ready & unscrambled_data_start & unscrambled_data_end & unscrambled_data;
      if and(sh_lock_status) and and(multi_block_lock) then
        if unscrambled_data_valid='1' and unscrambled_data_end='1' then
          write_enable    := '1';
        end if;
      end if;
      if fifo_reset_i_clk='1' then
        lane_fifo_wren    <= '0';
        write_enable      := '0';
      end if;
    end if;
  end process fifo_write_proc;

  lane_fifo : entity siriushdl.fifo_async_1_0
    generic map(
      g_data_width             => lane_fifo_data'length,
      g_pipe_width             => 1,
      g_size                   => g_lane_fifo_size,
      g_show_ahead             => false,
      g_almost_empty_threshold => g_start_margin,
      g_almost_full_threshold  => g_start_margin
    )
    port map(
      i_wrclk               => i_clk,
      i_wrreset             => fifo_reset_i_clk,
      i_wr_data             => lane_fifo_data,
      i_wren                => lane_fifo_wren,
      o_full_wrclk          => open,
      o_almost_full_wrclk   => open,
      o_count_wrclk         => o_lane_fifo_count(laneidx),
      o_fifo_overflow_wrclk => o_lane_fifo_overflow(laneidx),
      i_rdclk               => i_j204_rx_clk,
      i_rdreset             => fifo_reset,
      i_rden                => lane_fifo_rden,
      i_rd_pipe             => "0",
      o_rd_data             => lane_fifo_rd_data(laneidx),
      o_rddata_valid        => lane_fifo_rd_data_valid(laneidx),
      o_rd_pipe             => open,
      o_empty_rdclk         => open,
      o_almost_empty_rdclk  => lane_fifo_almost_empty(laneidx),
      o_count_rdclk         => lane_fifo_cnt(laneidx),
      o_fifo_underflow      => o_lane_fifo_underflow(laneidx)
    );
  
    o_frame_data(laneidx)     <= lane_fifo_rd_data(laneidx)(63 downto 0);

end generate sh_sync_gen;


  reset_double_regA : entity cern_general_cores.gc_sync_register
    generic map(
      g_no_timing => true,
      g_width   => 1
    ) 
    port map(
      clk_i     => i_clk,
      rst_n_a_i => '1', -- don't reset these
      d_i(0)    => fifo_reset,
      q_o(0)    => fifo_reset_i_clk
    ) ;

  endable_double_regA : entity cern_general_cores.gc_sync_register
    generic map(
      g_no_timing => true,
      g_width   => 1
    ) 
    port map(
      clk_i     => i_clk,
      rst_n_a_i => '1', -- don't reset these
      d_i(0)    => i_enable_jesd,
      q_o(0)    => jesd_enable_i_clk
    ) ;

  phy_rev_reg : entity cern_general_cores.gc_sync_register
    generic map(
      g_no_timing => true,
      g_width   => 1
    ) 
    port map(
      clk_i     => i_clk,
      rst_n_a_i => '1', -- don't reset these
      d_i(0)    => i_bit_rev_ctl,
      q_o(0)    => bit_rev_ctl_phy_clk
    ) ;
  bit_rev_crc_reg : entity cern_general_cores.gc_sync_register
    generic map(
      g_no_timing => true,
      g_width   => 1
    ) 
    port map(
      clk_i     => i_clk,
      rst_n_a_i => '1', -- don't reset these
      d_i(0)    => i_bit_rev_crc,
      q_o(0)    => bit_rev_crc_phyclk
    ) ;


read_state_machine : process (i_j204_rx_clk)
variable sys_ref_received : std_logic := '0';
begin
  if rising_edge(i_j204_rx_clk) then
    o_frame_start                 <= lane_fifo_rd_data(0)(65);
    o_frame_end                   <= lane_fifo_rd_data(0)(64);
    o_frame_data_valid            <= lane_fifo_rd_data_valid(0);

    lane_fifo_rd_data_valid_d     <= lane_fifo_rd_data_valid_d(lane_fifo_rd_data_valid_d'length-2 downto 0) & lane_fifo_rden;


    jesd_enable           <= jesd_enable(6 downto 0) & i_enable_jesd;
    sys_ref_delay         <= i_sys_ref_delay;
    sys_ref               <= i_sys_ref;
    sys_ref_d1            <= sys_ref;
    if sys_ref = '1' and sys_ref_d1='0' then
      sys_ref_cnt         <= (others => '0');
      sys_ref_received    := '1';
    end if;


    o_lane_alignment_error  <= lane_alignment_error;
    lane_alignment_error  <= '0';
    
    -- create error bit if lanes don't align as expected after the fifo
    for laneidx in 0 to (g_lanes-1) loop
      if lane_fifo_cnt(laneidx)<=g_error_margin then
        data_running_low(laneidx)     <= '1';
      else
        data_running_low(laneidx)     <= '0';
      end if;
      data_running_low_d1             <= or(data_running_low);
      if lane_fifo_rd_data_valid(laneidx)/=lane_fifo_rd_data_valid(0) then
        lane_alignment_error          <= '1';
        o_link_ready                  <= '0';
      end if;
      if lane_fifo_rd_data_valid(laneidx)='1' and lane_fifo_rd_data(laneidx)(66)='0' then
        o_link_ready                  <= '0';
      end if;
      if lane_fifo_rd_data_valid(laneidx)='1' and lane_fifo_rd_data(0)(65)/=lane_fifo_rd_data(laneidx)(65) then
        lane_alignment_error          <= '1';
        o_link_ready                  <= '0';
      end if;      
      if lane_fifo_rd_data_valid(laneidx)='1' and lane_fifo_rd_data(0)(64)/=lane_fifo_rd_data(laneidx)(64) then
        lane_alignment_error          <= '1';
        o_link_ready                  <= '0';
      end if;
    end loop; 
    if unsigned(lane_fifo_rd_data_valid_d)=0 and lane_fifo_rden='0' then  
      o_link_ready                    <= '0'; -- if there is no data, we're not ready
    end if;

    --lane_fifo_rden        <= '0';
    case jesd_lane_read_state is
      when idle =>
        if and(jesd_enable) ='1' and or(lane_fifo_almost_empty)='0' then
          -- ready to run!
          jesd_lane_read_state  <= wait_for_sysref;
          sys_ref_received      := '0';
          
        end if;
      when wait_for_sysref =>
        if sys_ref_received='1' then
          sys_ref_cnt           <= sys_ref_cnt + 1;
        end if;
        if sys_ref_cnt>=sys_ref_delay then
          sys_ref_received      := '0';
          lane_fifo_rden        <= '1';
          jesd_lane_read_state  <= lanerun;
          o_link_ready          <= '1';
        end if;
        if or(lane_fifo_almost_empty)='1' then
          -- we shouldn't get an empty lane but if we do go to the error state
          lane_fifo_rden        <= '0';
          jesd_lane_read_state  <= jesd_lane_error;
        end if;
      when lanerun =>
        -- there is no way out of here basically until jesd_enable is released.
        if or(data_running_low)='1' and data_running_low_d1='1' then
          -- we shouldn't get an empty lane but if we do go to the error state, if we're running low for two clocks something really bad has happened
          lane_fifo_rden        <= '0';
          jesd_lane_read_state  <= jesd_lane_error;
        end if;
      when jesd_lane_error=> -- @suppress "Dead state 'jesd_lane_error': state does not have outgoing transitions"
        -- when this occurs we just wait for software to disable and reneable us
        o_jesd_fifo_error       <= '1';
        --o_link_ready                 <= '0';
        null;
    end case;
    if jesd_enable(0)='0' then
      jesd_lane_read_state      <= idle;
      lane_fifo_rden            <= '0';
      fifo_reset                <= '1';
      sys_ref_received          := '0';
      o_jesd_fifo_error         <= '0';
    end if;
    if jesd_enable(1)='0' and jesd_enable(0)='1' then
      fifo_reset                <= '0'; -- release the reset a few cycles before the state machine is allowed to run.
    end if;
    if i_j204_rx_clk_reset='1' then
      jesd_lane_read_state      <= idle;
      lane_fifo_rden            <= '0';
      fifo_reset                <= '1';
      jesd_enable               <= (others => '0');
      sys_ref_received          := '0';
      o_jesd_fifo_error         <= '0';
    end if;
  end if;
end process read_state_machine;





end architecture jesd_mode30_lane_align_1_0_arch;