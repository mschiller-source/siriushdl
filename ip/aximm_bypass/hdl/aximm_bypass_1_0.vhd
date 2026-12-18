--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- AXI-MM bypass
-- Responds to AXI-MM writes and reads with fake responses as soon as controller
-- bus allows for a response. Allows for software to not crash when executing
-- reads to AXI-MM blocks that are optimized away for quick debug builds.
--------------------------------------------------------------------------------
-- Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA.
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
  use ieee.std_logic_1164.all;

library siriushdl;
  use siriushdl.pkg_sirius_axi_def.t_axi_mm_lite32_c_to_w;
  use siriushdl.pkg_sirius_axi_def.t_axi_mm_lite32_w_to_c;

entity aximm_bypass_1_0 is
  port(
    -------------------------
    -- AXI Clock/Reset
    -------------------------
    i_axi_mm_clk              : in  std_logic;
    i_axi_mm_reset            : in  std_logic;

    -------------------------
    -- AXI IF (AXI clock domain)
    -------------------------
    i_axi_mm_c_to_w           : in  t_axi_mm_lite32_c_to_w;
    o_axi_mm_w_to_c           : out t_axi_mm_lite32_w_to_c;

    i_axi_mm_fake_rd_data     : in  std_logic_vector(31 downto 0)
  );
end entity aximm_bypass_1_0;

architecture aximm_bypass_1_0_rtl of aximm_bypass_1_0 is

  -------------------------
  -- Signals
  -------------------------
  signal wr_addr_pending : std_logic;
  signal wr_req_pending  : std_logic;
  signal rd_req_pending  : std_logic;
  signal wr_ack          : std_logic;
  signal rd_ack          : std_logic;
  -- The ready outputs, to read them back
  signal awready         : std_logic;
  signal wready          : std_logic;
  signal arready         : std_logic;

begin

  -- AXI-MM fake read response is always 0's
  o_axi_mm_w_to_c.rdata   <= i_axi_mm_fake_rd_data;
  o_axi_mm_w_to_c.rresp   <= (others=>'0');

  -- AXI-MM fake write response is always 0's
  o_axi_mm_w_to_c.bresp   <= (others=>'0');

  -- AXI-MM fake must hold-off on generating a respond until the controller is ready to receive the response

  o_axi_mm_w_to_c.bvalid <= wr_ack;
  o_axi_mm_w_to_c.awready <= awready;
  o_axi_mm_w_to_c.wready  <= wready;
  o_axi_mm_w_to_c.arready <= arready;
  o_axi_mm_w_to_c.rvalid <= rd_ack;

  p_axi_mm_resp : process(i_axi_mm_clk)
    procedure reset is
    begin
      awready                 <= '0';
      wready                  <= '0';
      arready                 <= '0';
      wr_addr_pending         <= '0';
      wr_req_pending          <= '0';
      rd_req_pending          <= '0';
      wr_ack                  <= '0';
      rd_ack                  <= '0';
    end procedure;
  begin
    if(i_axi_mm_clk'event and i_axi_mm_clk='1') then
      if(i_axi_mm_reset='1') then
        reset;
      else
        --------------------------------
        -- Writes
        --------------------------------
        -- Latch write address. A request is pending once it has been accepted (valid and ready):
        -- ready is low in reset, and a valid that is already high then must not count twice.
        if(wr_ack='1') then
          wr_addr_pending <= '0';
          awready <= '1';
        elsif(wr_addr_pending='0') then
          awready <= not (i_axi_mm_c_to_w.awvalid and awready);
          wr_addr_pending <= i_axi_mm_c_to_w.awvalid and awready;
        else -- After the request but before the ACK
          awready <= '0';
        end if;

        -- Latch write requests
        if(wr_ack='1') then
          wr_req_pending <= '0';
          wready <= '1';
        elsif(wr_req_pending='0') then
          wready <= not (i_axi_mm_c_to_w.wvalid and wready);
          wr_req_pending <= i_axi_mm_c_to_w.wvalid and wready;
        else -- After the request but before the ACK
          wready <= '0';
        end if;

        -- Need to give ACKs time to clear pending signals before considering next op
        wr_ack <= '0'; -- DEFAULT
        if(wr_ack='0') then
          if(wr_addr_pending='1' and wr_req_pending='1' and i_axi_mm_c_to_w.bready='1') then
            wr_ack <= '1';
          end if;
        end if;

        --------------------------------
        -- Reads
        --------------------------------
        -- Latch read requests
        if(rd_ack='1') then
          rd_req_pending <= '0';
          arready <= '1';
        elsif(rd_req_pending='0') then
          arready <= not (i_axi_mm_c_to_w.arvalid and arready);
          rd_req_pending <= i_axi_mm_c_to_w.arvalid and arready;
        else -- After the request but before the ACK
          arready <= '0';
        end if;

        -- Need to give ACKs time to clear pending signals before considering next op
        rd_ack <= '0'; -- DEFAULT
        if(rd_ack='0') then
          if(rd_req_pending='1' and i_axi_mm_c_to_w.rready='1') then
            rd_ack <= '1';
          end if;
        end if;

      end if;
    end if;
  end process;

end architecture aximm_bypass_1_0_rtl;
