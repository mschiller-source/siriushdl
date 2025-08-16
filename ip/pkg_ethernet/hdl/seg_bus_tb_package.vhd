--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- Package that provides constants, types, functions, and procedures for
-- defining the transmission and reception of Ethernet frames via segmented bus interface.
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;
  use ieee.math_real.uniform;

library siriushdl;
  use siriushdl.pkg_sirius_def.f_log2_ceil;
  use siriushdl.pkg_sirius_def.f_div_ceil;
  use siriushdl.pkg_sirius_def.f_sum_slv;
  use siriushdl.pkg_sirius_def.integer_array;
  use siriushdl.pkg_sirius_def.slv_array;
  use siriushdl.pkg_sirius_def.natural_array;
  use siriushdl.seg_bus_package_common.all;
  use siriushdl.protocol_tb_package.all;
  use siriushdl.ethernet_tb_package.update_fcs;
  use siriushdl.random_tb_package.rand_int;

package seg_bus_tb_package is

  --------------------------------------------
  --------------------------------------------
  -- Types
  --------------------------------------------
  --------------------------------------------

  -- tx_latency:
  --    1 --> seg_bus_tx_if.valid driven same cycle seg_bus_ready='1' is sampled (valid='1' 1 clock after ready)
  --                 ____      ____      ____      ____      ____
  --      clk   ____|    |____|    |____|    |____|    |____|    |____
  --                   ___________________           ________________
  --      ready ______|                   |_________|
  --                          ^---------v
  --                             ___________________           ________________
  --      valid ________________|                   |_________|
  --
  --    2 --> seg_bus_tx_if.valid driven 1 cycle after seg_bus_ready='1' is sampled (valid='1' 2 clocks after ready)
  --                 ____      ____      ____      ____      ____
  --      clk   ____|    |____|    |____|    |____|    |____|    |____
  --                   ___________________           ________________
  --      ready ______|                   |_________|
  --                          ^-------------------v
  --                                       ___________________           ________________
  --      valid __________________________|                   |_________|
  --
  --    3 --> ...
  --    
  --    ...
  --
  -- frame_len_mode:
  --    0 --> Fixed (use frame_len_min)
  --    1 --> Incrementing (starting from frame_len_min)
  --    2 --> Random (~Uniform(frame_len_min, frame_len_max))
  --    3 --> Sequence (Repeats contents of frame_len_seq)
  --
  -- payload_fill_mode (see protocol_tb_package.vhd):
  --    - Sets the payload a byte at a time
  --    0 --> Fixed (use payload_byte)
  --    1 --> Incrementing (starting from 0)
  --    2 --> Random (~Uniform(0, 255))
  --
  -- sop_seg_mode:
  --    0 --> Optimal
  --      - Packs bus as tightly as possible when transmitting at full bus capacity (tx_rate_gbps<=0.0)
  --      - Starts a new packet using the most-significant segment when any time has elapsed between scheduled packets
  --
  --    1 --> Random
  --      - Starts each packet on a random starting segment
  --      - If full bus capacity has been requested (tx_rate_gbps<=0.0), the bus performance will be less than full capacity.
  --        When starting a new packet on the same word as the ending packet, the new packet starts on a random empty segment.
  --
  -- err_inject_mode:
  --    0 --> No errors injected
  --
  --    1 --> Fixed number of packets with a single bit error
  --
  --    2 --> Fixed number of packets with one segment producing an explicit tx_error
  --
  --    Comment on error probability (for applicable modes):
  --      err_inject_cnt packets out of the num_tx_pkts contain an error of some kind in a random location in the packet
  --      The probability of a packet containing an error updates as packets are transmitted
  --      Probability = (err_inject_cnt-injected)/(num_tx_pkts-transmitted)
  --      This allows for a random distribution of errored packets while still guaranteeing a specific number of errored packets
  --

  type tx_config_record is record
    seg_bus_width     : natural;
    num_segs          : natural;
    bus_clk_mhz       : real;
    tx_latency        : positive;
    num_tx_pkts       : natural;
    tx_rate_gbps      : real;
    sop_seg_mode      : natural;
    seed1             : integer;
    seed2             : integer;
    frame_len_mode    : natural;
    frame_len_min     : natural;
    frame_len_max     : natural;
    frame_len_seq     : natural_array(31 downto 0);
    payload_fill_mode : natural;
    payload_byte      : std_logic_vector(7 downto 0);
    add_fcs           : boolean;
    err_inject_mode   : natural;
    err_inject_cnt    : natural;
  end record;

  type tx_config_record_array is array (natural range <>) of tx_config_record;

  type tx_stats_record is record
    tx_pkts      : natural;
    tx_bytes     : natural;
    tx_rate_gbps : real;
    min_tx_frame : natural;
    max_tx_frame : natural;
    tx_errs      : natural;
  end record;

  type tx_stats_record_array is array (natural range <>) of tx_stats_record;

  -- bp_mode (back pressure):
  --  0 - Backpressure is never asserted (seg_bus_ready='1')
  --  
  --  1 - Backpressure is applied for a random number of clock cycles from a uniform distrubtion Uniform(bp_min_on, bp_max_on)
  --      Backpressure is then released for a random number of clock cycles from a uniform distrubtioff Uniform(bp_min_off, bp_max_off)
  type rx_config_record is record
    seg_bus_width                : natural;
    num_segs                     : natural;
    actual_seg_bus_clk_mhz       : real;
    target_avg_seg_bus_clk_mhz   : real;
    num_rx_pkts                  : natural;
    seed1                        : integer;
    seed2                        : integer;
    bp_mode                      : natural;
    bp_min_on                    : natural;
    bp_max_on                    : natural;
    bp_min_off                   : natural;
    bp_max_off                   : natural;
    check_fcs                    : boolean;
    output_pkt                   : boolean;
  end record;

  type rx_config_record_array is array (natural range <>) of rx_config_record;
  
  type rx_stats_record is record
    last_rx_byte_len : natural;
    rx_pkts          : natural;
    rx_bytes         : natural;
    rx_rate_gbps     : real;
    min_rx_frame     : natural;
    max_rx_frame     : natural;
    rx_errs          : natural;
    fcs_errs         : natural;
  end record;

  type rx_stats_record_array is array (natural range <>) of rx_stats_record;

  type backpressure_state_record is record
    on0_off1         : std_logic;
    on_off_cnt       : natural;
    on_off_target    : natural;
    credit           : real;
  end record;
  --------------------------------------------
  --------------------------------------------
  -- (more) Constants
  --------------------------------------------
  --------------------------------------------
  constant tx_config_null : tx_config_record := (
    seg_bus_width     => 0,
    num_segs          => 0,
    bus_clk_mhz       => 0.0,
    tx_latency        => 1,
    num_tx_pkts       => 0,
    tx_rate_gbps      => 0.0,
    sop_seg_mode      => 0,
    seed1             => 0,
    seed2             => 0,
    frame_len_mode    => 0,
    frame_len_min     => 0,
    frame_len_max     => 0,
    frame_len_seq     => (others=>0),
    payload_fill_mode => 0,
    payload_byte      => x"00",
    add_fcs           => true,
    err_inject_mode   => 0,
    err_inject_cnt    => 0
  );

  constant tx_stats_null : tx_stats_record := (
    tx_pkts      => 0,
    tx_bytes     => 0,
    tx_rate_gbps => 0.0,
    min_tx_frame => 0,
    max_tx_frame => 0,
    tx_errs      => 0
  );

  constant rx_config_null : rx_config_record := (
    seg_bus_width               => 0,
    num_segs                    => 0,
    actual_seg_bus_clk_mhz      => 0.0,
    target_avg_seg_bus_clk_mhz  => 0.0,
    num_rx_pkts                 => 0,
    seed1                       => 0,
    seed2                       => 0,
    bp_mode                     => 0,
    bp_min_on                   => 0,
    bp_max_on                   => 0,
    bp_min_off                  => 0,
    bp_max_off                  => 0,
    check_fcs                   => true,
    output_pkt                  => false
  );
  
  constant rx_stats_null : rx_stats_record := (
    last_rx_byte_len => 0,
    rx_pkts          => 0,
    rx_bytes         => 0,
    rx_rate_gbps     => 0.0,
    min_rx_frame     => 0,
    max_rx_frame     => 0,
    rx_errs          => 0,
    fcs_errs         => 0
  );

  constant backpressure_state_null : backpressure_state_record := (
    on0_off1         => '0',
    on_off_cnt       => 0,
    on_off_target    => 0,
    credit           => 0.0
  );

  --------------------------------------------
  --------------------------------------------
  -- Functions
  --------------------------------------------
  --------------------------------------------

  --------------------------------------------
  --------------------------------------------
  -- Procedures
  --------------------------------------------
  --------------------------------------------
  procedure get_frame_byte_len(         tx_config           : in    tx_config_record;
                               variable seed1               : inout integer;
                               variable seed2               : inout integer;
                               variable last_frame_byte_len : in    natural;
                               variable last_frame_index    : in    natural;
                               variable next_frame_byte_len : out   natural;
                               variable next_frame_index    : out   natural);

  -- seg_bus_tx transmits the provided Ethernet frame using the provided tx_config
  procedure seg_bus_tx(       tx_config       : in  tx_config_record;
                              frame_wrapper   : in  protocol_wrapper_record;
                       signal now_ns          : in  std_logic_vector(31 downto 0);
                       signal seg_bus_clk     : in  std_logic;
                       signal seg_bus_ready   : in  std_logic;
                       signal seg_bus_tx_if   : out seg_bus_if_record;
                       signal tx_error        : out std_logic_vector;
                       signal tx_stats        : out tx_stats_record);

  procedure get_backpressure(         rx_config          : in    rx_config_record;
                             variable seed1              : inout integer;
                             variable seed2              : inout integer;
                             variable backpressure_state : inout backpressure_state_record;
                             signal   ready              : out   std_logic);


  -- seg_bus_rx receives Ethernet frames over-and-over using expectations provided by the rx_config
  procedure seg_bus_rx(       rx_config     : in  rx_config_record;
                       signal now_ns        : in  std_logic_vector(31 downto 0);
                       signal seg_bus_clk   : in  std_logic;
                       signal seg_bus_ready : out std_logic;
                       signal seg_bus_rx_if : in  seg_bus_if_record;
                       signal rx_error      : in  std_logic_vector;
                       signal rx_stats      : out rx_stats_record);

  -- seg_bus_rx receives Ethernet frames over-and-over using expectations provided by the rx_config
  -- outputs rx_frames as protocol_frame_records to allow for additional parsing/processing
  procedure collect_packets(       rx_config     : in  rx_config_record;
                            signal seg_bus_clk   : in  std_logic;
                            signal seg_bus_rx_if : in  seg_bus_if_record;
                            signal rx_frame_valid: out std_logic;
                            signal rx_frame      : out protocol_frame_record);


end package;

package body seg_bus_tb_package is
  --------------------------------------------
  --------------------------------------------
  -- Functions
  --------------------------------------------
  --------------------------------------------

  --------------------------------------------
  --------------------------------------------
  -- Procedures
  --------------------------------------------
  --------------------------------------------
  procedure get_frame_byte_len(         tx_config           : in    tx_config_record;
                               variable seed1               : inout integer;
                               variable seed2               : inout integer;
                               variable last_frame_byte_len : in    natural;
                               variable last_frame_index    : in    natural;
                               variable next_frame_byte_len : out   natural;
                               variable next_frame_index    : out   natural) is
    constant seg1_min_frame_bytes : natural := tx_config.seg_bus_width/8+1;
  begin
    next_frame_index := 0;
    if(tx_config.frame_len_mode=0) then
      -- Fixed
      next_frame_byte_len := tx_config.frame_len_min;
    elsif(tx_config.frame_len_mode=1) then
      -- Incrementing
      if(last_frame_byte_len=tx_config.frame_len_max) then
        next_frame_byte_len := tx_config.frame_len_min;
      else
        next_frame_byte_len := last_frame_byte_len + 1;
      end if;
    elsif(tx_config.frame_len_mode=2) then
      -- Random
      rand_int(tx_config.frame_len_min, tx_config.frame_len_max, seed1, seed2, next_frame_byte_len);
    elsif(tx_config.frame_len_mode=3) then
      -- Sequence
      if(last_frame_index=tx_config.frame_len_seq'length-1) then
        next_frame_byte_len := tx_config.frame_len_seq(0);
        next_frame_index := 0;
      else
        next_frame_byte_len := tx_config.frame_len_seq(last_frame_index+1);
        next_frame_index := last_frame_index+1;
      end if;
    else
      assert (false) report "seg_bus_package.vhd, get_frame_byte_len(...): Provided an invalid frame_len_mode." severity failure;
    end if;

    if(tx_config.num_segs=1) then
      if(next_frame_byte_len*8<=tx_config.seg_bus_width) then
        assert (false) report "seg_bus_package.vhd, get_frame_byte_len(...): seg_bus_if_record cannot signal SOP/EOP using only 1 word w/ 1 segment." & lf &
                              "Overriding requested packet size of " & integer'image(next_frame_byte_len) & " with the minimum accepted value of " & integer'image(seg1_min_frame_bytes) severity warning;
        next_frame_byte_len := seg1_min_frame_bytes;
      end if;
    end if;
  end procedure;

  procedure seg_bus_tx(       tx_config       : in tx_config_record;
                              frame_wrapper   : in protocol_wrapper_record;
                       signal now_ns          : in std_logic_vector(31 downto 0);
                       signal seg_bus_clk     : in std_logic;
                       signal seg_bus_ready   : in  std_logic;
                       signal seg_bus_tx_if   : out seg_bus_if_record;
                       signal tx_error        : out std_logic_vector;
                       signal tx_stats        : out tx_stats_record) is
    constant bits_per_seg           : natural := seg_bus_tx_if.data(0)'length;
    constant bytes_per_seg          : natural := bits_per_seg/8;
    --constant num_segs_log           : natural := f_log2_ceil(seg_bus_tx_if.data'length);
    -- Shaping
    variable current_tx_duration    : real;
    variable tx_time_ns             : real;
    -- SOP assignment
    variable sop_seg_seed1          : integer;
    variable sop_seg_seed2          : integer;
    variable sop_seg_assignment     : natural;
    -- Frame Generation
    variable frame_len_seed1        : integer;
    variable frame_len_seed2        : integer;
    variable last_frame_byte_len    : natural;
    variable last_frame_index       : natural;
    variable current_frame_seg_len  : natural;
    variable current_frame_byte_len : natural;
    variable current_frame_index    : natural;
    variable payload_byte_len       : natural;
    variable payload_config         : payload_config_record;
    variable payload_state          : payload_state_record;
    variable inject_err             : boolean;
    variable injected_cnt           : natural;
    variable err_seed1              : integer;
    variable err_seed2              : integer;
    variable err_prob               : real;
    variable random_scalar          : real;
    variable err_loc_seg            : natural;
    variable err_loc_byte           : natural;
    variable err_loc_bit            : natural;
    -- Signaling
    variable tx_en_i                : std_logic_vector(tx_config.tx_latency downto 1);
    variable seg_assignment         : natural;
    variable new_pkt                : boolean;
    variable max_bytes_from_segs    : natural;
    -- Payload/FCS
    variable last_word_full         : boolean;
    variable segs_rem               : natural;
    variable frame_byte             : slv_array(0 to 0)(7 downto 0);
    variable fcs_remainder          : std_logic_vector(31 downto 0);
    variable seg_data               : std_logic_vector(bits_per_seg-1 downto 0);
    variable byte_index             : natural;
    -- Stats
    variable now_ns_sop_first_pkt   : natural;
    variable now_ns_sop_last_pkt    : natural;
    variable tx_stats_i             : tx_stats_record;
  begin

    ---------------------------------------
    -- Initialize a few things
    ---------------------------------------
    -- seed1 and seed2 must be variables to be compatible with underlying usage of math_real.uniform
    -- reassign them here since there are no restrictions on tx_config
    sop_seg_seed1   := tx_config.seed1;
    sop_seg_seed2   := tx_config.seed2;
    frame_len_seed1 := tx_config.seed1;
    frame_len_seed2 := tx_config.seed2;
    current_frame_seg_len  := f_div_ceil(tx_config.frame_len_max, bytes_per_seg);
    current_frame_byte_len := tx_config.frame_len_max;
    current_frame_index    := tx_config.frame_len_seq'length-1;
    last_word_full := true;
    tx_time_ns := 0.0;
    payload_config.payload_fill_mode := tx_config.payload_fill_mode;
    payload_config.payload_byte      := tx_config.payload_byte;
    payload_state.seed1 := tx_config.seed1;
    payload_state.seed2 := tx_config.seed2;
    payload_state.payload_byte := (others=>'1');
    err_seed1 := tx_config.seed1;
    err_seed2 := tx_config.seed2;
    injected_cnt := 0;

    -- The SOP indication for the seg_bus is inferred by the location of '0' and '1' on the inframe port
    -- Make sure there is at least one clock cycle of of all zeroes so the very first SOP can be detected
    wait until (seg_bus_clk'event and seg_bus_clk='1');
    seg_bus_if_null(seg_bus_tx_if);
    tx_error <= (tx_config.num_segs-1 downto 0 =>'0');

    seg_assignment := tx_config.num_segs-1;
    tx_stats_i := tx_stats_null;
    for pkt in 0 to tx_config.num_tx_pkts-1 loop
      ---------------------------------------
      -- Settle on a frame length
      ---------------------------------------
      new_pkt := true;
      -- By setting the initial remainder of the FCS calculation to all '1's, this inverts the first 32 bits of the message as required by Ethernet
      -- The remainder of each FCS update is first subtracted from the initial data (up to the first 32 bits)
      fcs_remainder := (others=>'1');

      -- Get a new frame size based on the configured frame_len_mode
      last_frame_byte_len := current_frame_byte_len;
      last_frame_index    := current_frame_index;
      get_frame_byte_len(tx_config, frame_len_seed1, frame_len_seed2, last_frame_byte_len, last_frame_index, current_frame_byte_len, current_frame_index);

      if(tx_config.add_fcs) then
        if(current_frame_byte_len < frame_wrapper.header_byte_len + frame_wrapper.trailer_byte_len + 4) then
          assert (false) report "seg_bus_package.vhd: provided protocol_wrapper_record header+trailer+FCS larger than min configured frame length. Overriding to smallest size possible." severity error;
          current_frame_byte_len := frame_wrapper.header_byte_len + frame_wrapper.trailer_byte_len + 4;
        end if;

        payload_byte_len := current_frame_byte_len - frame_wrapper.header_byte_len - frame_wrapper.trailer_byte_len - 4;
      else
        if(current_frame_byte_len < frame_wrapper.header_byte_len + frame_wrapper.trailer_byte_len) then
          assert (false) report "seg_bus_package.vhd: provided protocol_wrapper_record header+trailer larger than min configured frame length. Overriding to smallest size possible.." severity error;
          current_frame_byte_len := frame_wrapper.header_byte_len + frame_wrapper.trailer_byte_len;
        end if;

        payload_byte_len := current_frame_byte_len - frame_wrapper.header_byte_len - frame_wrapper.trailer_byte_len;
      end if;
      current_frame_seg_len := f_div_ceil(current_frame_byte_len,bytes_per_seg);

      payload_config.payload_byte_len  := payload_byte_len;

      if(tx_config.err_inject_mode=1) then
        -- Packets with single bit errors
        assert(tx_config.err_inject_cnt/=0) report "seg_bus_package.vhd: Ambiguous tx_config for injecting errors." severity failure;
        err_prob := real((tx_config.err_inject_cnt-injected_cnt))/real((tx_config.num_tx_pkts-pkt));
        uniform(err_seed1, err_seed2, random_scalar);
        if(random_scalar<=err_prob or err_prob>=1.0) then
          inject_err := true;
          -- Generate an errored packet with an error in a random location byte/bit
          rand_int(0, current_frame_byte_len-1, err_seed1, err_seed2, err_loc_byte);
          rand_int(0, 7, err_seed1, err_seed2, err_loc_bit);
          injected_cnt := injected_cnt + 1;
        else
          inject_err := false;
        end if;
      elsif(tx_config.err_inject_mode=2) then
        -- Packets with a single segment producing an explicit tx_error
        assert(tx_config.err_inject_cnt/=0) report "seg_bus_package.vhd: Ambiguous tx_config for injecting errors." severity failure;
        err_prob := real((tx_config.err_inject_cnt-injected_cnt))/real((tx_config.num_tx_pkts-pkt));
        uniform(err_seed1, err_seed2, random_scalar);
        if(random_scalar<=err_prob or err_prob>=1.0) then
          inject_err := true;
          -- Generate an errored packet with an error in a random location byte/bit
          -- Note: err_loc_seg is in reference to a specific segs_rem count value
          -- Generate a random segs_rem count which ranges from 1 to current_frame_seg_len
          rand_int(1, current_frame_seg_len, err_seed1, err_seed2, err_loc_seg);
          injected_cnt := injected_cnt + 1;
        else
          inject_err := false;
        end if;
      else
        inject_err := false;
      end if;
      ---------------------------------------
      -- Reset counts to prepare for transmission
      ---------------------------------------
      segs_rem   := current_frame_seg_len;
      max_bytes_from_segs := segs_rem * bytes_per_seg;
      byte_index := 0;

      ---------------------------------------
      -- Shape as needed
      -- Handle starting SOP location
      ---------------------------------------
      -- Only shape if there is a valid TX rate given
      if(tx_config.tx_rate_gbps>0.0) then
        while(real(to_integer(unsigned(now_ns)))<tx_time_ns) loop
          wait until (seg_bus_clk'event and seg_bus_clk='1');
        end loop;
        -- If shaped at all, always close out the last word while waiting for the next available transmission time
        last_word_full := true;
        
        if(tx_config.sop_seg_mode=0) then -- Optimal
          -- Starting a new word here so go with the highest numbered segment
          sop_seg_assignment := tx_config.num_segs-1;
        elsif(tx_config.sop_seg_mode=1) then -- Random
          -- Starting a new word here so pick a random segment to start on
          -- (any are valid)
          rand_int(0, tx_config.num_segs-1, sop_seg_seed1, sop_seg_seed2, sop_seg_assignment);
        else
          assert (false) report "seg_bus_package.vhd: Unsupported sop_seg_mode" severity failure;
        end if;
        -- Now we can transmit
        current_tx_duration := real(current_frame_byte_len*8) / tx_config.tx_rate_gbps;
        tx_time_ns := real(to_integer(unsigned(now_ns))) + current_tx_duration;
      else -- No shaping
        if(tx_config.sop_seg_mode=0) then -- Optimal
          if(last_word_full) then
            sop_seg_assignment := tx_config.num_segs-1;
          else
            -- Pick up where the word left off
            sop_seg_assignment := seg_assignment;
          end if;
        elsif(tx_config.sop_seg_mode=1) then -- Random
          if(last_word_full) then
            -- Starting a new word here so pick a random segment to start on
            -- (any are valid)
            rand_int(0, tx_config.num_segs-1, sop_seg_seed1, sop_seg_seed2, sop_seg_assignment);
          else
            -- Pick up where the word left off
            -- (any of the reamining are valid)
            rand_int(0, seg_assignment, sop_seg_seed1, sop_seg_seed2, sop_seg_assignment);
          end if;
        else
          assert (false) report "seg_bus_package.vhd: Unsupported sop_seg_mode" severity failure;
        end if;
      end if;


      ---------------------------------------
      -- Transmit the frame
      ---------------------------------------
      while(segs_rem>0) loop
        if(last_word_full) then
          -- Only wait for the next word if the last word was full
          wait until (seg_bus_clk'event and seg_bus_clk='1');
          -- Clear out the tx_error signal in case an errored packet was requested
          tx_error <= (tx_config.num_segs-1 downto 0 =>'0');
          if(tx_config.tx_latency>1) then
            tx_en_i(tx_en_i'left downto 1) := tx_en_i(tx_en_i'left-1 downto 1) & seg_bus_ready;
          else
            tx_en_i(1) := seg_bus_ready;
          end if;
        end if;

        -- If the next packet starts on a different segment than it would have otherwise
        -- clear out the segments in between the previous and next packet
        if(new_pkt) then
          new_pkt := false;
          if(sop_seg_assignment/=seg_assignment) then
            -- Clear out any inframes in between the start of the next packet
            for seg in seg_assignment downto sop_seg_assignment+1 loop
              seg_bus_tx_if.inframe(seg)   <= '0';
              seg_bus_tx_if.eop_empty(seg) <= (seg_bus_tx_if.eop_empty(0)'range=>'0');
              seg_bus_tx_if.data(seg)      <= (seg_bus_tx_if.data(0)'range=>'0');
            end loop;
            seg_assignment := sop_seg_assignment;
          end if;
          if(pkt=0) then
            now_ns_sop_first_pkt := to_integer(unsigned(now_ns));
          else
            now_ns_sop_last_pkt := to_integer(unsigned(now_ns));
          end if;
        end if;

        if(tx_en_i(tx_config.tx_latency)='1') then
          seg_bus_tx_if.valid <= '1';
          if(segs_rem=1) then 
            seg_bus_tx_if.eop_empty(seg_assignment) <= std_logic_vector(to_unsigned(max_bytes_from_segs - current_frame_byte_len,seg_bus_tx_if.eop_empty(0)'length));
            seg_bus_tx_if.inframe(seg_assignment) <= '0';
          else
            seg_bus_tx_if.eop_empty(seg_assignment) <= (seg_bus_tx_if.eop_empty(0)'range=>'0');
            seg_bus_tx_if.inframe(seg_assignment) <= '1';
          end if;

          ---------------------------------------
          -- Manage Frame Data
          ---------------------------------------
          for byte in bytes_per_seg-1 downto 0 loop
            if(byte_index<=frame_wrapper.header_byte_len-1) then
              -- Header
              frame_byte(0) := frame_wrapper.header_data(byte_index);
              if(tx_config.add_fcs) then
                fcs_remainder := update_fcs(fcs_remainder, frame_byte(0));
              end if;

            elsif(byte_index>=frame_wrapper.header_byte_len and
                  byte_index<=(frame_wrapper.header_byte_len+payload_byte_len)-1) then
              -- Payload
              get_payload_byte(payload_config, payload_state);
              frame_byte(0) := std_logic_vector(payload_state.payload_byte);
              if(tx_config.add_fcs) then
                fcs_remainder := update_fcs(fcs_remainder, frame_byte(0));
              end if;

            elsif(byte_index>=(frame_wrapper.header_byte_len+payload_byte_len) and
                  byte_index<=(frame_wrapper.header_byte_len+payload_byte_len+frame_wrapper.trailer_byte_len)-1) then
              -- Trailer
              frame_byte(0) := frame_wrapper.trailer_data(byte_index-frame_wrapper.header_byte_len-payload_byte_len);
              if(tx_config.add_fcs) then
                fcs_remainder := update_fcs(fcs_remainder, frame_byte(0));
              end if;

            elsif(tx_config.add_fcs) then
              if(byte_index>=(frame_wrapper.header_byte_len+payload_byte_len+frame_wrapper.trailer_byte_len) and
                    byte_index<=(frame_wrapper.header_byte_len+payload_byte_len+frame_wrapper.trailer_byte_len+4)-1) then
                -- FCS
                if(byte_index=current_frame_byte_len-4) then
                  -- The remainder of the CRC calculation is inverted and placed in the FCS field of the frame
                  fcs_remainder := not(fcs_remainder);
                  frame_byte(0) := fcs_remainder(31 downto 24);
                elsif(byte_index=current_frame_byte_len-3) then
                  frame_byte(0) := fcs_remainder(23 downto 16);
                elsif(byte_index=current_frame_byte_len-2) then
                  frame_byte(0) := fcs_remainder(15 downto 8);
                elsif(byte_index=current_frame_byte_len-1) then
                  frame_byte(0) := fcs_remainder(7 downto 0);
                end if;
              end if;
            else
              frame_byte(0) := (others=>'0');
            end if;

            -- Inject 1 bit error at the correct location if this frame has been selected for an error
            if(inject_err) then
              if(tx_config.err_inject_mode=1) then
                -- Packets with single bit errors
                if(byte_index=err_loc_byte) then
                  -- Flip the bit at the error location
                  frame_byte(0)(err_loc_bit) := not(frame_byte(0)(err_loc_bit));
                  tx_stats_i.tx_errs := tx_stats_i.tx_errs + 1;
                  inject_err := false;
                end if;
              elsif(tx_config.err_inject_mode=2) then
                -- Packets with a single segment producing an explicit tx_error
                if(segs_rem=err_loc_seg) then
                  tx_error(seg_assignment) <= '1';
                  tx_stats_i.tx_errs := tx_stats_i.tx_errs + 1;
                  inject_err := false;
                end if;
              end if;
            end if;

            seg_data((byte+1)*8-1 downto byte*8) := frame_byte(0);
            byte_index := byte_index + 1;
          end loop;
          seg_bus_tx_if.data(seg_assignment) <= seg_data;

          if(seg_assignment=0) then
            seg_assignment := tx_config.num_segs-1;
            last_word_full := true;
          else
            seg_assignment := seg_assignment - 1;
            last_word_full := false;
          end if;
          if(segs_rem>0) then
            segs_rem := segs_rem - 1;
          end if;
        else
          seg_bus_tx_if.valid     <= '0';
        end if;
      end loop;

      ---------------------------------------
      -- Clean up
      ---------------------------------------
      if(tx_config.tx_rate_gbps>0.0) then
        -- Need to finish out this word when shaping
        -- Make sure to clear out any stale fragment data leftover from the previous cycle
        if(not last_word_full) then
          for seg in seg_assignment downto 0 loop
            seg_bus_tx_if.inframe(seg)   <= '0';
            seg_bus_tx_if.eop_empty(seg) <= (seg_bus_tx_if.eop_empty(0)'range=>'0');
            seg_bus_tx_if.data(seg)      <= (seg_bus_tx_if.data(0)'range=>'0');
          end loop;
        end if;
        wait until (seg_bus_clk'event and seg_bus_clk='1');
        seg_bus_if_null(seg_bus_tx_if);
        -- Clear out the tx_error signal in case an errored packet was requested
        tx_error <= (tx_config.num_segs-1 downto 0=>'0');
      end if;

      ---------------------------------------
      -- TX Stats
      ---------------------------------------
      -- Calculate TX rate first so tx_bytes wont't updated first
      -- Need to calculate the TX rate using the bytes of the previous back / sop-to-sop time
      if(pkt/=0) then
        -- It is possible to receive 2 SOPs on the same clock cycle on the very first word being analyzed
        -- in which case now_ns will be the same for both SOPs.
        -- In this scenario, just delay the computation of the RX rate to avoid a divide by 0 problem
        if(now_ns_sop_last_pkt/=now_ns_sop_first_pkt) then
          tx_stats_i.tx_rate_gbps := real(tx_stats_i.tx_bytes*8)/real(now_ns_sop_last_pkt-now_ns_sop_first_pkt);
        end if;
      end if;

      tx_stats_i.tx_pkts  := tx_stats_i.tx_pkts  + 1;
      tx_stats_i.tx_bytes := tx_stats_i.tx_bytes + current_frame_byte_len;
      if(pkt=0) then
        tx_stats_i.min_tx_frame := current_frame_byte_len;
        tx_stats_i.max_tx_frame := current_frame_byte_len;
      else
        if(tx_stats_i.min_tx_frame>current_frame_byte_len) then
          tx_stats_i.min_tx_frame := current_frame_byte_len;
        end if;

        if(tx_stats_i.max_tx_frame<current_frame_byte_len) then
          tx_stats_i.max_tx_frame := current_frame_byte_len;
        end if;
      end if;

      tx_stats <= tx_stats_i;
    end loop;

    ---------------------------------------
    -- Clean up
    ---------------------------------------
    -- Make sure to clear out any stale fragment data leftover from the previous cycle
    if(not last_word_full) then
      for seg in seg_assignment downto 0 loop
        seg_bus_tx_if.inframe(seg)   <= '0';
        seg_bus_tx_if.eop_empty(seg) <= (seg_bus_tx_if.eop_empty(0)'range=>'0');
        seg_bus_tx_if.data(seg)      <= (seg_bus_tx_if.data(0)'range=>'0');
      end loop;
    end if;
    wait until (seg_bus_clk'event and seg_bus_clk='1');
    seg_bus_if_null(seg_bus_tx_if);
    tx_error <= (tx_config.num_segs-1 downto 0 =>'0');
  end procedure;

  procedure get_backpressure(         rx_config          : in    rx_config_record;
                             variable seed1              : inout integer;
                             variable seed2              : inout integer;
                             variable backpressure_state : inout backpressure_state_record;
                             signal   ready              : out   std_logic) is
    variable v_credit : real := 0.0;
  begin
    ready <= '1'; -- DEFAULT
    if(rx_config.bp_mode=0) then
      -- No backpressure
      ready <= '1';

    elsif(rx_config.bp_mode=1) then
      -- Random
      if(backpressure_state.on_off_cnt<backpressure_state.on_off_target) then
        if(backpressure_state.on0_off1='0') then
          ready <= '0';
        else
          ready <= '1';
        end if;
        backpressure_state.on_off_cnt := backpressure_state.on_off_cnt + 1;
      end if;
      
      -- If the current backpressure cycle (on/off) satisfies the target
      -- Swap to off/on for the next iteration
      if(backpressure_state.on_off_cnt=backpressure_state.on_off_target) then
        backpressure_state.on_off_cnt := 0;
        if(backpressure_state.on0_off1='0') then
          backpressure_state.on0_off1 := '1';
          rand_int(rx_config.bp_min_off, rx_config.bp_max_off, seed1, seed2, backpressure_state.on_off_target);
        else
          backpressure_state.on0_off1 := '0';
          rand_int(rx_config.bp_min_on, rx_config.bp_max_on, seed1, seed2, backpressure_state.on_off_target);
        end if;
      end if;

    elsif(rx_config.bp_mode=2) then
      backpressure_state.credit := backpressure_state.credit + rx_config.target_avg_seg_bus_clk_mhz;
      if(backpressure_state.credit > rx_config.target_avg_seg_bus_clk_mhz) then
        ready <= '1';
        backpressure_state.credit := backpressure_state.credit - rx_config.actual_seg_bus_clk_mhz;
      else
        ready <= '0';
      end if;
    else
      ready <= '1';
      assert (false) report "seg_bus_package.vhd: Provided bp_mode not supported. Defaulting to no backpressure" severity error;
    end if;
  end procedure;

  procedure seg_bus_rx(       rx_config     : in  rx_config_record;
                       signal now_ns        : in  std_logic_vector(31 downto 0);
                       signal seg_bus_clk   : in  std_logic;
                       signal seg_bus_ready : out std_logic;
                       signal seg_bus_rx_if : in  seg_bus_if_record;
                       signal rx_error      : in  std_logic_vector;
                       signal rx_stats      : out rx_stats_record ) is
    constant bits_per_seg           : natural := rx_config.seg_bus_width/rx_config.num_segs;
    constant bytes_per_seg          : natural := bits_per_seg/8;
    --constant num_segs_log           : natural := f_log2_ceil(rx_config.num_segs);
    variable seed1, seed2           : integer;
    -- Control and Reception
    variable backpressure_state     : backpressure_state_record := backpressure_state_null;
    variable pkt_cnt                : natural;
    variable seg_data               : std_logic_vector(seg_bus_rx_if.data(0)'range);
    variable frame_byte             : slv_array(0 to 0)(7 downto 0);
    variable fcs_remainder          : std_logic_vector(31 downto 0);
    variable seg_in_frame           : std_logic_vector(seg_bus_rx_if.data'range);
    variable seg_in_frame_d         : std_logic_vector(seg_bus_rx_if.data'range);
    variable seg_eop_empty          : natural_array(seg_bus_rx_if.data'range);
    variable sop                    : std_logic;
    variable in_frame               : std_logic;
    variable eop                    : std_logic;
    --variable eop_seg_loc            : natural;
    variable seg_cnt                : natural;
    variable byte_index             : natural;
    variable final_byte_cnt         : natural;
    -- Stats
    variable now_ns_sop_first_pkt   : natural;
    variable now_ns_sop_last_pkt    : natural;
    variable rx_stats_i             : rx_stats_record;
  begin

    ---------------------------------------
    -- Initialize a few things
    ---------------------------------------
    rx_stats_i := rx_stats_null;
    seed1      := rx_config.seed1;
    seed2      := rx_config.seed2;

    -- The SOP indication for the seg_bus is inferred by the location of '0' and '1' on the inframe port
    -- Seed the delayed copies to detect SOP/EOP right away
    seg_in_frame     := (others=>'0');
    seg_in_frame_d   := (others=>'0');
    seg_eop_empty    := (others=>0);

    seg_cnt := 0;
    pkt_cnt := 0;
    byte_index := 0;
    fcs_remainder := (others=>'1');

    while(pkt_cnt<rx_config.num_rx_pkts) loop
      ---------------------------------------
      -- Manage Backpressure and Process Frame
      ---------------------------------------
      wait until (seg_bus_clk'event and seg_bus_clk='1');
      get_backpressure(rx_config, seed1, seed2, backpressure_state, seg_bus_ready);
      if(seg_bus_rx_if.valid='1') then
        -- Count up any RX errors (only once per valid word)
        rx_stats_i.rx_errs := rx_stats_i.rx_errs + f_sum_slv(rx_error);

        for seg in rx_config.num_segs-1 downto 0 loop
          -- Assign to variables for consistency with nomenclature below
          seg_in_frame(seg)  := seg_bus_rx_if.inframe(seg);
          seg_eop_empty(seg) := to_integer(unsigned(seg_bus_rx_if.eop_empty(seg)));
          seg_data           := seg_bus_rx_if.data(seg);
      
          -- Look for frame boundaries on the bus
          if(seg=rx_config.num_segs-1) then
            if(seg_in_frame(seg)='1' and seg_in_frame_d(0)='0') then
              sop := '1';
              eop := '0';
              in_frame := '1';
            elsif(seg_in_frame(seg)='0' and seg_in_frame_d(0)='1') then
              sop := '0';
              eop := '1';
              in_frame := '1';
            elsif(seg_in_frame(seg)='1' and seg_in_frame_d(0)='1') then
              sop := '0';
              eop := '0';
              in_frame := '1';
            else
              sop := '0';
              eop := '0';
              in_frame := '0';
            end if;
          else
            if(seg_in_frame(seg)='1' and seg_in_frame(seg+1)='0') then
              sop := '1';
              eop := '0';
              in_frame := '1';
            elsif(seg_in_frame(seg)='0' and seg_in_frame(seg+1)='1') then
              sop := '0';
              eop := '1';
              in_frame := '1';
            elsif(seg_in_frame(seg)='1' and seg_in_frame(seg+1)='1') then
              sop := '0';
              eop := '0';
              in_frame := '1';
            else
              sop := '0';
              eop := '0';
              in_frame := '0';
            end if;
          end if;

          if(in_frame='1') then
            seg_cnt := seg_cnt + 1;

            if(sop='1') then
              if(pkt_cnt=0) then
                now_ns_sop_first_pkt := to_integer(unsigned(now_ns));
              else
                now_ns_sop_last_pkt := to_integer(unsigned(now_ns));
                -- It is possible to receive 2 SOPs on the same clock cycle on the very first word being analyzed
                -- in which case now_ns will be the same for both SOPs.
                -- In this scenario, just delay the computation of the RX rate to avoid a divide by 0 problem
                if(now_ns_sop_last_pkt/=now_ns_sop_first_pkt) then
                  rx_stats_i.rx_rate_gbps := real(rx_stats_i.rx_bytes*8)/real(now_ns_sop_last_pkt-now_ns_sop_first_pkt);
                end if;
              end if;

              -- Update the FCS
              for byte in bytes_per_seg-1 downto 0 loop
                frame_byte(0) := seg_data((byte+1)*8-1 downto byte*8);
                if(rx_config.check_fcs) then
                  fcs_remainder := update_fcs(fcs_remainder,frame_byte(0));
                end if;
                byte_index := byte_index + 1;
              end loop;
            elsif(eop='1') then
              final_byte_cnt := seg_cnt*bytes_per_seg - seg_eop_empty(seg);

              -- Update the FCS
              for byte in bytes_per_seg-1 downto 0 loop
                frame_byte(0) := seg_data((byte+1)*8-1 downto byte*8);
                if(rx_config.check_fcs) then
                  fcs_remainder := update_fcs(fcs_remainder,frame_byte(0));
                end if;
                byte_index := byte_index + 1;
                if(byte_index=final_byte_cnt) then
                  exit;
                end if;
              end loop;

              -- Update rx_stats
              rx_stats_i.rx_pkts := rx_stats_i.rx_pkts + 1;
              rx_stats_i.rx_bytes := rx_stats_i.rx_bytes + final_byte_cnt;
              rx_stats_i.last_rx_byte_len := final_byte_cnt;
              if(pkt_cnt=0) then
                rx_stats_i.min_rx_frame := final_byte_cnt;
                rx_stats_i.max_rx_frame := final_byte_cnt;
              else
                if(final_byte_cnt<rx_stats_i.min_rx_frame) then
                  rx_stats_i.min_rx_frame := final_byte_cnt;
                end if;

                if(final_byte_cnt>rx_stats_i.max_rx_frame) then
                  rx_stats_i.max_rx_frame := final_byte_cnt;
                end if;
              end if;

              -- Check the FCS
              if(rx_config.check_fcs) then
                -- Compare RX'd residue vs. expected residue
                if(fcs_remainder /= x"C704DD7B") then
                   rx_stats_i.fcs_errs := rx_stats_i.fcs_errs + 1;
                end if;
              end if;

              ---------------------------------------
              -- Clean Up
              ---------------------------------------
              seg_cnt := 0;
              pkt_cnt := pkt_cnt + 1;
              byte_index := 0;
              fcs_remainder := (others=>'1');
            else
              -- Update the FCS
              for byte in bytes_per_seg-1 downto 0 loop
                frame_byte(0) := seg_data((byte+1)*8-1 downto byte*8);
                if(rx_config.check_fcs) then
                  fcs_remainder := update_fcs(fcs_remainder,frame_byte(0));
                end if;
                byte_index := byte_index + 1;
              end loop;
            end if;
          end if;

          seg_in_frame_d := seg_in_frame;
        end loop;
      end if;
      rx_stats <= rx_stats_i;
    end loop;
    seg_bus_ready <= '0';
    wait for 1 ps; -- Make sure delta delay on stats assignment after last packet has a chance to happen before returning
  end procedure;

  -- seg_bus_rx receives Ethernet frames over-and-over using expectations provided by the rx_config
  -- outputs rx_frames as protocol_frame_records to allow for additional parsing/processing
  procedure collect_packets(       rx_config     : in  rx_config_record;
                            signal seg_bus_clk   : in  std_logic;
                            signal seg_bus_rx_if : in  seg_bus_if_record;
                            signal rx_frame_valid: out std_logic;
                            signal rx_frame      : out protocol_frame_record) is
    constant bits_per_seg           : natural := rx_config.seg_bus_width/rx_config.num_segs;
    constant bytes_per_seg          : natural := bits_per_seg/8;
    -- Control and Reception
    variable pkt_cnt                : natural;
    variable seg_data               : std_logic_vector(seg_bus_rx_if.data(0)'range);
    variable frame_byte             : slv_array(0 to 0)(7 downto 0);
    variable seg_in_frame           : std_logic_vector(seg_bus_rx_if.data'range);
    variable seg_in_frame_d         : std_logic_vector(seg_bus_rx_if.data'range);
    variable seg_eop_empty          : natural_array(seg_bus_rx_if.data'range);
    variable sop                    : std_logic;
    variable in_frame               : std_logic;
    variable eop                    : std_logic;
    --variable eop_seg_loc            : natural;
    variable seg_cnt                : natural;
    variable byte_index             : natural;
    variable final_byte_cnt         : natural;
    variable v_rx_frame             : protocol_frame_record;
  begin

    ---------------------------------------
    -- Initialize a few things
    ---------------------------------------
    rx_frame_valid   <= '0';
    -- The SOP indication for the seg_bus is inferred by the location of '0' and '1' on the inframe port
    -- Seed the delayed copies to detect SOP/EOP right away
    seg_in_frame     := (others=>'0');
    seg_in_frame_d   := (others=>'0');
    seg_eop_empty    := (others=>0);

    seg_cnt := 0;
    pkt_cnt := 0;
    byte_index := 0;

    v_rx_frame.frame_byte_len := 0;
    v_rx_frame.frame_data := (others=>(others=>'0'));
    while(pkt_cnt<rx_config.num_rx_pkts) loop
      ---------------------------------------
      -- Manage Backpressure and Process Frame
      ---------------------------------------
      wait until (seg_bus_clk'event and seg_bus_clk='1');
      rx_frame_valid <= '0'; -- DEFAULT
      if(seg_bus_rx_if.valid='1') then

        for seg in rx_config.num_segs-1 downto 0 loop
          -- Assign to variables for consistency with nomenclature below
          seg_in_frame(seg)  := seg_bus_rx_if.inframe(seg);
          seg_eop_empty(seg) := to_integer(unsigned(seg_bus_rx_if.eop_empty(seg)));
          seg_data           := seg_bus_rx_if.data(seg);
      
          -- Look for frame boundaries on the bus
          if(seg=rx_config.num_segs-1) then
            if(seg_in_frame(seg)='1' and seg_in_frame_d(0)='0') then
              sop := '1';
              eop := '0';
              in_frame := '1';
            elsif(seg_in_frame(seg)='0' and seg_in_frame_d(0)='1') then
              sop := '0';
              eop := '1';
              in_frame := '1';
            elsif(seg_in_frame(seg)='1' and seg_in_frame_d(0)='1') then
              sop := '0';
              eop := '0';
              in_frame := '1';
            else
              sop := '0';
              eop := '0';
              in_frame := '0';
            end if;
          else
            if(seg_in_frame(seg)='1' and seg_in_frame(seg+1)='0') then
              sop := '1';
              eop := '0';
              in_frame := '1';
            elsif(seg_in_frame(seg)='0' and seg_in_frame(seg+1)='1') then
              sop := '0';
              eop := '1';
              in_frame := '1';
            elsif(seg_in_frame(seg)='1' and seg_in_frame(seg+1)='1') then
              sop := '0';
              eop := '0';
              in_frame := '1';
            else
              sop := '0';
              eop := '0';
              in_frame := '0';
            end if;
          end if;

          if(in_frame='1') then
            seg_cnt := seg_cnt + 1;

            if(sop='1') then
              -- Reset the temp v_rx_frame variable to prevent stale parts of a potentially larger previous packet from lingering
              v_rx_frame.frame_byte_len := 0;
              v_rx_frame.frame_data := (others=>(others=>'0'));
              -- Gather frame bytes
              for byte in bytes_per_seg-1 downto 0 loop
                v_rx_frame.frame_data(byte_index) := seg_data((byte+1)*8-1 downto byte*8);
                byte_index := byte_index + 1;
              end loop;
            elsif(eop='1') then
              final_byte_cnt := seg_cnt*bytes_per_seg - seg_eop_empty(seg);
              v_rx_frame.frame_byte_len := final_byte_cnt;

              -- Update the FCS
              for byte in bytes_per_seg-1 downto 0 loop
                v_rx_frame.frame_data(byte_index) := seg_data((byte+1)*8-1 downto byte*8);
                byte_index := byte_index + 1;
                if(byte_index=final_byte_cnt) then
                  exit;
                end if;
              end loop;

              -- Only update the output signal when the final bits of the packet are collected
              rx_frame_valid <= '1';
              rx_frame <= v_rx_frame;

              ---------------------------------------
              -- Clean Up
              ---------------------------------------
              seg_cnt := 0;
              pkt_cnt := pkt_cnt + 1;
              byte_index := 0;
            else
              -- Update the FCS
              for byte in bytes_per_seg-1 downto 0 loop
                v_rx_frame.frame_data(byte_index) := seg_data((byte+1)*8-1 downto byte*8);
                byte_index := byte_index + 1;
              end loop;
            end if;
          end if;

          seg_in_frame_d := seg_in_frame;
        end loop;
      end if;
    end loop;
    wait for 1 ps; -- Make sure delta delay on stats assignment after last packet has a chance to happen before returning
  end procedure;

end package body;