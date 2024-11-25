library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;
  use ieee.std_logic_misc.and_reduce;

library work;
  use work.pkg_sirius_def.f_log2_ceil;
  use work.pkg_sirius_def.f_div_ceil;
  use work.pkg_sirius_def.integer_array;
  use work.ethernet_package.ethernet_frame_wrapper;
  use work.ethernet_package.ethernet_frame_raw;
  use work.random_package.rand_int;
  use work.common_types.natural_array;
  use work.common_types.slv8_array;
  use work.common_types.slv64_array;

package seg_bus_package is
  --------------------------------------------
  --------------------------------------------
  -- Constants
  --------------------------------------------
  --------------------------------------------
  constant max_data_path_width : natural := 1024;
  constant max_num_segs        : natural := 16;
  
  -- The data for the segmented bus is defined as an array with max_num_segs of fragments that are 64 bits each
  -- These 64-bit fragments can be aggregated to form segments of arbitrary width
  -- Segments can be larger than 64-bits (using more than fragment) but segments can't be any smaller than a fragment
  constant frag_size_bits      : natural := 64;
  constant frag_size_bytes     : natural := frag_size_bits/8;

  --------------------------------------------
  --------------------------------------------
  -- Types
  --------------------------------------------
  --------------------------------------------

  -- Common definition of a segmented bus 
  type seg_bus_if_record is record
      data      : slv64_array(max_num_segs-1 downto 0);
      valid     : std_logic;
      inframe   : std_logic_vector(max_num_segs-1 downto 0);
      eop_empty : slv8_array(max_num_segs-1 downto 0);
      seg_map   : integer_array(max_num_segs-1 downto 0); -- debug only
  end record;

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
  --
  -- payload_fill_mode:
  --    0 --> Fixed (use frame_len_min)
  --    1 --> Incrementing (starting from frame_len_min)
  --    2 --> Random (~Uniform(frame_len_min, frame_len_max))
  type tx_config_record is record
    seg_bus_width     : natural;
    num_segs          : natural;
    tx_latency        : positive;
    num_tx_pkts       : natural;
    tx_rate_gbps      : real;
    seed1             : integer;
    seed2             : integer;
    frame_len_mode    : natural;
    frame_len_min     : natural;
    frame_len_max     : natural;
    payload_fill_mode : natural;
    payload_byte      : std_logic_vector(7 downto 0);
  end record;

  type tx_stats_record is record
    tx_bytes     : natural;
    min_tx_frame : natural;
    max_tx_frame : natural;
  end record;

  type rx_config_record is record
    seg_bus_width                : natural;
    num_segs                     : natural;
    actual_seg_bus_clk_mhz       : real;
    target_avg_seg_bus_clk_mhz   : real;
    num_rx_pkts                  : natural;
  end record;
  
  type rx_stats_record is record
    last_rx_byte_len : natural;
    rx_pkts          : natural;
    rx_bytes         : natural;
    rx_rate_gbps     : real;
    min_rx_frame     : natural;
    max_rx_frame     : natural;
    bus_errs         : natural;
  end record;
  --------------------------------------------
  --------------------------------------------
  -- (more) Constants
  --------------------------------------------
  --------------------------------------------
  constant seg_bus_if_null : seg_bus_if_record := (
      data      => (others=>(others=>'0')),
      valid     => '0',
      inframe   => (others=>'0'),
      eop_empty => (others=>(others=>'0')),
      seg_map   => (others=>-1)
  );

  constant tx_config_null : tx_config_record := (
    seg_bus_width     => 0,
    num_segs          => 0,
    tx_latency        => 1,
    num_tx_pkts       => 0,
    tx_rate_gbps      => 0.0,
    seed1             => 0,
    seed2             => 0,
    frame_len_mode    => 0,
    frame_len_min     => 0,
    frame_len_max     => 0,
    payload_fill_mode => 0,
    payload_byte      => x"00"
  );

  constant tx_stats_null : tx_stats_record := (
    tx_bytes     => 0,
    min_tx_frame => 0,
    max_tx_frame => 0
  );

  constant rx_config_null : rx_config_record := (
    seg_bus_width               => 0,
    num_segs                    => 0,
    actual_seg_bus_clk_mhz      => 0.0,
    target_avg_seg_bus_clk_mhz  => 0.0,
    num_rx_pkts                 => 0
  );
  
  constant rx_stats_null : rx_stats_record := (
    last_rx_byte_len => 0,
    rx_pkts          => 0,
    rx_bytes         => 0,
    rx_rate_gbps     => 0.0,
    min_rx_frame     => 0,
    max_rx_frame     => 0,
    bus_errs         => 0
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
                               variable next_frame_byte_len : out   natural);

  procedure get_payload_byte(         tx_config         : in    tx_config_record;
                             variable seed1             : inout integer;
                             variable seed2             : inout integer;
                             variable last_payload_byte : in    unsigned(7 downto 0);
                             variable next_payload_byte : out   unsigned(7 downto 0));

  -- seg_bus_tx transmits the provided Ethernet frame using the provided tx_config
  procedure seg_bus_tx(       tx_config       : in  tx_config_record;
                              ethernet_frame  : in  ethernet_frame_wrapper;
                       signal now_ns          : in  std_logic_vector(31 downto 0);
                       signal seg_bus_clk     : in  std_logic;
                       signal seg_bus_ready   : in  std_logic;
                       signal seg_bus_tx_if   : out seg_bus_if_record;
                       signal tx_stats        : out tx_stats_record);

  -- seg_bus_rx receives Ethernet frames over-and-over using expectations provided by the rx_config
  procedure seg_bus_rx(       rx_config     : in  rx_config_record;
                       signal now_ns        : in  std_logic_vector(31 downto 0);
                       signal seg_bus_clk   : in  std_logic;
                       signal seg_bus_ready : out std_logic;
                       signal seg_bus_rx_if : in  seg_bus_if_record;
                       signal frame_valid   : out std_logic;
                       signal raw_frame     : out ethernet_frame_raw;
                       signal rx_stats      : out rx_stats_record);
end package;

package body seg_bus_package is
  --------------------------------------------
  --------------------------------------------
  -- Procedures
  --------------------------------------------
  --------------------------------------------
  procedure get_frame_byte_len(         tx_config           : in    tx_config_record;
                               variable seed1               : inout integer;
                               variable seed2               : inout integer;
                               variable last_frame_byte_len : in    natural;
                               variable next_frame_byte_len : out   natural) is
    constant seg1_min_frame_bytes : natural := tx_config.seg_bus_width/8+1;
  begin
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
    else
      -- Random
      rand_int(tx_config.frame_len_min, tx_config.frame_len_max, seed1, seed2, next_frame_byte_len);
    end if;

    if(tx_config.num_segs=1) then
      if(next_frame_byte_len*8<=tx_config.seg_bus_width) then
        assert (false) report "seg_bus_package.vhd, get_frame_byte_len(...): seg_bus_if_record cannot signal SOP/EOP using only 1 word w/ 1 segment." & lf &
                              "Overriding requested packet size of " & integer'image(next_frame_byte_len) & " with the minimum accepted value of " & integer'image(seg1_min_frame_bytes) severity warning;
        next_frame_byte_len := seg1_min_frame_bytes;
      end if;
    end if;
  end procedure;

  procedure get_payload_byte(         tx_config         : in    tx_config_record;
                             variable seed1             : inout integer;
                             variable seed2             : inout integer;
                             variable last_payload_byte : in    unsigned(7 downto 0);
                             variable next_payload_byte : out   unsigned(7 downto 0)) is
    variable payload_byte_int : natural;
  begin
    if(tx_config.payload_fill_mode=0) then
      -- Fixed payload
      next_payload_byte := unsigned(tx_config.payload_byte);
    elsif(tx_config.payload_fill_mode=1) then
      -- Incrementing payload
      next_payload_byte := last_payload_byte+1;
    else -- payload_fill_mode=2
      -- Random payload
      rand_int(0, 255, seed1, seed2, payload_byte_int);
      next_payload_byte := to_unsigned(payload_byte_int,next_payload_byte'length);
    end if;
  end procedure;

  --------------------------------------------
  --------------------------------------------
  -- Procedures
  --------------------------------------------
  --------------------------------------------
  procedure seg_bus_tx(       tx_config       : in tx_config_record;
                              ethernet_frame  : in ethernet_frame_wrapper;
                       signal now_ns          : in std_logic_vector(31 downto 0);
                       signal seg_bus_clk     : in std_logic;
                       signal seg_bus_ready   : in  std_logic;
                       signal seg_bus_tx_if   : out seg_bus_if_record;
                       signal tx_stats        : out tx_stats_record) is
    constant bits_per_seg           : natural := tx_config.seg_bus_width/tx_config.num_segs;
    constant bytes_per_seg          : natural := bits_per_seg/8;
    constant num_segs_log           : natural := f_log2_ceil(tx_config.num_segs);
    constant num_fragments          : natural := tx_config.seg_bus_width/frag_size_bits;
    constant frags_per_seg          : natural := bits_per_seg/frag_size_bits;
    variable tx_en_i                : std_logic_vector(tx_config.tx_latency downto 1);
    variable frag_cnt               : natural;
    variable seg_assignment         : natural;
    variable frag_assignment        : natural;
    variable seed1                  : integer;
    variable seed2                  : integer;
    variable last_frame_byte_len    : natural;
    variable current_frame_byte_len : natural;
    variable max_bytes_from_segs    : natural;
    variable last_word_full         : boolean;
    variable segs_rem               : natural;
    variable frags_rem              : natural;
    variable frag_data              : std_logic_vector(frag_size_bits-1 downto 0);
    variable byte_index             : natural;
    variable last_payload_byte      : unsigned(7 downto 0);
    variable payload_byte           : unsigned(7 downto 0);
    variable payload_byte_len       : natural;
    variable payload_byte_cnt       : natural;
    variable tx_stats_i             : tx_stats_record;
  begin
    assert (tx_config.seg_bus_width<=max_data_path_width) report "seg_bus_package.vhd, seg_bus_tx(...): Max supported bus width is " & integer'image(max_data_path_width) severity failure;
    assert (tx_config.num_segs<=max_num_segs) report "seg_bus_package.vhd, seg_bus_tx(...): Max supported number of segments is " & integer'image(max_num_segs) severity failure;
    assert (bits_per_seg>=frag_size_bits) report "seg_bus_package.vhd, seg_bus_tx(...): A segment must be greater than or equal to " & integer'image(frag_size_bits) & " bits" severity failure;

    -- seed1 and seed2 must be variables to be compatible with underlying usage of math_real.uniform
    -- reassign them here since there are no restrictions on tx_config
    seed1 := tx_config.seed1;
    seed2 := tx_config.seed2;
    current_frame_byte_len := tx_config.frame_len_min;
    last_word_full := true;

    -- The SOP indication for the seg_bus is inferred by the location of '0' and '1' on the inframe port
    -- Make sure there is at least one clock cycle of of all zeroes so the very first SOP can be detected
    wait until (seg_bus_clk'event and seg_bus_clk='1');
    seg_bus_tx_if <= seg_bus_if_null;

    -- Segments can span any of the 16 8-byte words that make up the data
    seg_bus_tx_if.seg_map <= (others=>-1);
    frag_cnt := 0;
    seg_assignment := tx_config.num_segs-1;
    for frag in num_fragments-1 downto 0 loop
      if(frag_cnt=frags_per_seg-1) then
        seg_bus_tx_if.seg_map(frag) <= seg_assignment;
        if(seg_assignment=0) then
          seg_assignment := tx_config.num_segs-1;
        else
          seg_assignment := seg_assignment - 1;
        end if;
        frag_cnt := 0;
      else
        seg_bus_tx_if.seg_map(frag) <= seg_assignment;
        frag_cnt := frag_cnt + 1;
      end if;
    end loop;

    frag_assignment := num_fragments-1;
    seg_assignment := tx_config.num_segs-1;
    tx_stats_i := tx_stats_null;
    for pkt in 0 to tx_config.num_tx_pkts-1 loop
      -- Get a new frame size based on the configured frame_len_mode
      last_frame_byte_len := current_frame_byte_len;
      get_frame_byte_len(tx_config, seed1, seed2, last_frame_byte_len, current_frame_byte_len);

      if(ethernet_frame.trailer_present) then
        payload_byte_len := current_frame_byte_len - ethernet_frame.header_byte_len - ethernet_frame.trailer_byte_len;
      else
        payload_byte_len := current_frame_byte_len - ethernet_frame.header_byte_len;
      end if;
      payload_byte_cnt := 0;

      segs_rem   := f_div_ceil(current_frame_byte_len*8,bits_per_seg);
      frags_rem  := f_div_ceil(current_frame_byte_len*8,frag_size_bits);
      max_bytes_from_segs := segs_rem * bytes_per_seg;
      byte_index := 0;
      payload_byte := to_unsigned(0,payload_byte'length);
      -- Don't do shaping for now

      if(pkt=tx_config.num_tx_pkts-1) then
        null;
      end if;

      while(segs_rem>0) loop
        if(last_word_full) then
          -- Only wait for the next word if the last word was full
          wait until (seg_bus_clk'event and seg_bus_clk='1');
          if(tx_config.tx_latency>1) then
            tx_en_i(tx_en_i'left downto 1) := tx_en_i(tx_en_i'left-1 downto 1) & seg_bus_ready;
          else
            tx_en_i(1) := seg_bus_ready;
          end if;
        end if;
        if(tx_en_i(tx_config.tx_latency)='1') then
          seg_bus_tx_if.valid <= '1';
          -- Apply data starting at the next fragment (i.e. fragment 15)
          for frag in frags_per_seg-1 downto 0 loop
            if(segs_rem=1) then 
              seg_bus_tx_if.eop_empty(frag_assignment) <= std_logic_vector(to_unsigned(max_bytes_from_segs - current_frame_byte_len,8));
              seg_bus_tx_if.inframe(frag_assignment) <= '0';
            else
              seg_bus_tx_if.eop_empty(frag_assignment) <= (others=>'0');
              seg_bus_tx_if.inframe(frag_assignment) <= '1';
            end if;

            for byte in frag_size_bytes-1 downto 0 loop
              if(byte_index>ethernet_frame.header_byte_len-1 and
                 payload_byte_cnt < payload_byte_len) then
                last_payload_byte := payload_byte;
                get_payload_byte(tx_config, seed1, seed2, last_payload_byte, payload_byte);
                frag_data((byte+1)*8-1 downto byte*8) := std_logic_vector(payload_byte);
                payload_byte_cnt := payload_byte_cnt + 1;
              else
                frag_data((byte+1)*8-1 downto byte*8) := ethernet_frame.data(byte_index);
                byte_index := byte_index + 1;
              end if;
            end loop;
            seg_bus_tx_if.data(frag_assignment) <= frag_data;
            if(frag_assignment=0) then
              frag_assignment := num_fragments-1;
              last_word_full := true;
            else
              frag_assignment := frag_assignment - 1;
              last_word_full := false;
            end if;
            if(frags_rem>0) then
              frags_rem := frags_rem - 1;
            end if;
          end loop;

          segs_rem := segs_rem - 1;

          if(segs_rem=0) then
            null;
          end if;
        else
          seg_bus_tx_if.valid     <= '0';
        end if;
      end loop;

      -- Update the TX stats per packet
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
    -- Make sure to clear out any stale fragment data leftover from the previous cycle
    if(not last_word_full) then
      for frag in frag_assignment downto 0 loop
        seg_bus_tx_if.inframe(frag)   <= '0';
        seg_bus_tx_if.eop_empty(frag) <= (others=>'0');
        seg_bus_tx_if.data(frag)      <= (others=>'0');
      end loop;
    end if;
    wait until (seg_bus_clk'event and seg_bus_clk='1');
    seg_bus_tx_if <= seg_bus_if_null;
  end procedure;

  procedure seg_bus_rx(       rx_config     : in  rx_config_record;
                       signal now_ns        : in  std_logic_vector(31 downto 0);
                       signal seg_bus_clk   : in  std_logic;
                       signal seg_bus_ready : out std_logic;
                       signal seg_bus_rx_if : in  seg_bus_if_record;
                       signal frame_valid   : out std_logic;
                       signal raw_frame     : out ethernet_frame_raw;
                       signal rx_stats      : out rx_stats_record) is
    constant bits_per_seg           : natural := rx_config.seg_bus_width/rx_config.num_segs;
    constant bytes_per_seg          : natural := bits_per_seg/8;
    constant num_segs_log           : natural := f_log2_ceil(rx_config.num_segs);
    constant num_fragments          : natural := rx_config.seg_bus_width/frag_size_bits;
    constant frags_per_seg          : natural := bits_per_seg/frag_size_bits;
    variable credit                 : real;
    variable now_ns_sop_first_pkt   : natural;
    variable now_ns_sop_last_pkt    : natural;
    variable pkt_cnt                : natural;
    variable frag_assignment        : natural;
    variable frag_in_frame          : std_logic_vector(frags_per_seg-1 downto 0);
    variable frag_eop_empty         : natural_array(frags_per_seg-1 downto 0);
    variable seg_data               : std_logic_vector(frags_per_seg*frag_size_bits-1 downto 0);
    variable seg_in_frame           : std_logic_vector(rx_config.num_segs-1 downto 0);
    variable seg_in_frame_d         : std_logic_vector(rx_config.num_segs-1 downto 0);
    variable seg_eop_empty          : natural_array(rx_config.num_segs-1 downto 0);
    variable sop                    : std_logic;
    variable sop_frag_loc           : natural;
    variable in_frame               : std_logic;
    variable eop                    : std_logic;
    variable eop_seg_loc            : natural;
    variable seg_cnt                : natural;
    variable byte_index             : natural;
    variable final_byte_cnt         : natural;
    variable rx_stats_i             : rx_stats_record;
  begin
    assert (rx_config.seg_bus_width<=max_data_path_width) report "seg_bus_package.vhd, seg_bus_rx(...): Max supported bus width is " & integer'image(max_data_path_width) severity failure;
    assert (rx_config.num_segs<=max_num_segs) report "seg_bus_package.vhd, seg_bus_rx(...): Max supported number of segments is " & integer'image(max_num_segs) severity failure;
    assert (bits_per_seg>=frag_size_bits) report "seg_bus_package.vhd, seg_bus_rx(...): A segment must be greater than or equal to " & integer'image(frag_size_bits) & " bits" severity failure;

    rx_stats_i := rx_stats_null;
    credit := 0.0;

    -- The SOP indication for the seg_bus is inferred by the location of '0' and '1' on the inframe port
    -- Seed the delayed copies to detect SOP/EOP right away
    frag_in_frame    := (others=>'0');
    frag_eop_empty   := (others=>0);
    seg_in_frame     := (others=>'0');
    seg_in_frame_d   := (others=>'0');
    seg_eop_empty    := (others=>0);

    pkt_cnt := 0;
    while(pkt_cnt<rx_config.num_rx_pkts) loop
      frag_assignment := num_fragments-1;
      wait until (seg_bus_clk'event and seg_bus_clk='1');
      credit := credit + rx_config.target_avg_seg_bus_clk_mhz;
      if(credit > rx_config.target_avg_seg_bus_clk_mhz) then
        seg_bus_ready <= '1';
        credit := credit - rx_config.actual_seg_bus_clk_mhz;
      else
        seg_bus_ready <= '0';
      end if;
      if(seg_bus_rx_if.valid='1') then
        for seg in rx_config.num_segs-1 downto 0 loop
          -- Collect the in_frame signal internally first
          for frag in frags_per_seg-1 downto 0 loop
            frag_in_frame(frag) := seg_bus_rx_if.inframe(frag_assignment);
            frag_eop_empty(frag) := to_integer(unsigned(seg_bus_rx_if.eop_empty(frag_assignment)));
            seg_data((frag+1)*frag_size_bits-1 downto frag*frag_size_bits) := seg_bus_rx_if.data(frag_assignment);
            if(frag_assignment=0) then
              frag_assignment := num_fragments-1;
            else
              frag_assignment := frag_assignment - 1;
            end if;
          end loop;

          -- Assign the frag versions of the signals to seg versions
          seg_in_frame(seg) := and_reduce(frag_in_frame);
          seg_eop_empty(seg) := frag_eop_empty(0);
      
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

          -- Assign len/data to the raw Ethernet frame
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
              byte_index := 0;
            elsif(eop='1') then
              final_byte_cnt := seg_cnt*bytes_per_seg - seg_eop_empty(seg);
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
              -- Can now reset seg_cnt after calculating the final blen
              seg_cnt := 0;
              -- Can now increment packet count after initializing min/max
              pkt_cnt := pkt_cnt + 1;
            end if;

            for byte in bytes_per_seg-1 downto 0 loop
              if(byte_index < final_byte_cnt) then
                raw_frame.data(byte_index) <= seg_data((byte+1)*8-1 downto byte*8);
                byte_index := byte_index + 1;
              else
                exit;
              end if;
            end loop;

            raw_frame.frame_byte_len <= byte_index;
          end if;
          seg_in_frame_d := seg_in_frame;
          rx_stats <= rx_stats_i;
        end loop;
      end if;
    end loop;
    seg_bus_ready <= '0';
  end procedure;

end package body;