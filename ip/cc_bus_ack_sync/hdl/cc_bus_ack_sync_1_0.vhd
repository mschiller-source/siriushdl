library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library cern_general_cores;
library siriushdl;
use siriushdl.pkg_sirius_def.all;

entity cc_bus_ack_sync_1_0 is
  generic(
    g_delay_valid_clkb_cycles     : integer range 2 to 255 := 2;
    g_extra_pipe_regs             : natural := 0;
    g_data_width                  : positive := 32
  );
  port(
    i_clkA                        : in std_logic;
    i_reset_clkA                  : in std_logic;
    i_data_clkA                   : in std_logic_vector(g_data_width-1 downto 0);
    i_data_valid_clkA             : in std_logic;
    o_data_ready_clkA             : out std_logic; -- operates like AXI Tready, When '0' we can not accept data (even if i_Data_valid='1') when '1' data will be accepted
    
    i_clkB                        : in std_logic;
    i_reset_clkB                  : in std_logic;
    o_data                        : out std_logic_vector(g_data_width-1 downto 0);
    o_data_valid                  : out std_logic
  );
end entity cc_bus_ack_sync_1_0;

architecture cc_bus_ack_sync_1_0_arch of cc_bus_ack_sync_1_0 is
signal ready_for_new_data         : std_logic;
signal pulse_sync_ready           : std_logic;
signal latched_data_clkA          : std_logic_vector(g_data_width-1 downto 0);
signal latched_data_clkB          : std_logic_vector(g_data_width-1 downto 0);

signal send_valid_to_output_side  : std_logic;
signal data_valid_p_clkB          : std_logic;
signal data_captured_clkA         : std_logic;
signal data_valid_delay           : std_logic_vector(g_delay_valid_clkb_cycles-1 downto 0);
signal return_ack                 : std_logic;
signal pulse_sync_ready_clkB      : std_logic;

signal data_reg                   : slv_array(g_extra_pipe_regs+1 downto 0)(g_data_width-1 downto 0);
signal data_valid_reg             : std_logic_vector(g_extra_pipe_regs+1 downto 0);

begin

o_data_ready_clkA <= ready_for_new_data and pulse_sync_ready;

A_to_B_pulseSyncInst : entity work.cc_pulse_sync_1_0
  port map(
    i_clkA                 => i_clkA,
    i_clkA_reset           => i_reset_clkA,
    i_input_pulse_clkA     => send_valid_to_output_side,
    o_ready_for_pulse_clkA => pulse_sync_ready,
    o_pulse_ack_clkA       => open,
    i_clkB                 => i_clkB,
    i_clkB_reset           => i_reset_clkB,
    o_output_pulse_clkB    => data_valid_p_clkB
  ) ;
B_to_A_pulseSyncInst : entity work.cc_pulse_sync_1_0
  port map(
    i_clkA                 => i_clkB,
    i_clkA_reset           => i_reset_clkB,
    i_input_pulse_clkA     => return_ack,
    o_ready_for_pulse_clkA => pulse_sync_ready_clkB,
    o_pulse_ack_clkA       => open,
    i_clkB                 => i_clkA,
    i_clkB_reset           => i_reset_clkA,
    o_output_pulse_clkB    => data_captured_clkA
  ) ;

data_double_reg : entity cern_general_cores.gc_sync_register
  generic map(
    g_width   => g_data_width
  ) 
  port map(
    clk_i     => i_clkB,
    rst_n_a_i => '1', -- don't reset these
    d_i       => latched_data_clkA,
    q_o       => latched_data_clkB
  ) ;


data_input_proc : process(i_clkA)
begin
  if rising_edge(i_clkA) then
    send_valid_to_output_side     <= '0';
    if pulse_sync_ready='1' and ready_for_new_data='1' then
      if i_data_valid_clkA='1' then
        ready_for_new_data        <= '0';
        latched_data_clkA         <= i_data_clkA;
        send_valid_to_output_side <= '1';
      end if;
    end if;
    if data_captured_clkA='1' then
      ready_for_new_data          <= '1';
    end if;
    
    
    if i_reset_clkA='1' then
      ready_for_new_data          <= '1';
    end if;
  end if;
  
end process data_input_proc;
    
data_output_proc : process (i_clkB)
variable delay_ack : std_logic := '0';
begin
  if rising_edge(i_clkB) then
    data_valid_delay <= data_valid_delay(data_valid_delay'length-2 downto 0) & data_valid_p_clkB;

    return_ack      <= '0';
    if delay_ack='1' and pulse_sync_ready_clkB='1' then
        return_ack  <= '1';
        delay_ack   := '0';
    end if;
    if data_valid_delay(data_valid_delay'length-1)='1' then
        delay_ack := '1';
    end if;
    if data_valid_delay(data_valid_delay'length-1)='1' then
      data_reg(0)      <= latched_data_clkB;
    end if;
    data_valid_reg(0) <= data_valid_delay(data_valid_delay'length-1);
    data_reg(data_reg'length-1 downto 1) <= data_reg(data_reg'length-2 downto 0);
    data_valid_reg(data_valid_reg'length-1 downto 1) <= data_valid_reg(data_valid_reg'length-2 downto 0);
  end if;
end process data_output_proc;

o_data <= data_reg(g_extra_pipe_regs);
o_data_valid <= data_valid_reg(g_extra_pipe_regs);
    

end architecture cc_bus_ack_sync_1_0_arch;
