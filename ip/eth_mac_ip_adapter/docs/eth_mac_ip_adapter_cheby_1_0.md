# eth_mac_ip_adapter

## 1. Memory map summary

| HW address | Type | Name | Description |
| --- | --- | --- | --- |
| `0x00-0x07` | SUBMAP | ip_resets | bit 0 = reconfig reset; bit 1 = global IP reset; bit 2 = tx reset; bit3 = rx reset; bit4 = main reset for clock domain... |
| `0x00` | REG | [ip_resets.ResetControl](#21-ip_resetsresetcontrol) | Controls Reset for a Reset Domain.  Each bit indicates a different staged reset domain |
| `0x04` | REG | [ip_resets.ResetStatus](#22-ip_resetsresetstatus) | Indicates the current Status of Reset |
| `0x08` | REG | [ip_reset_acks](#23-ip_reset_acks) | IP reset ACK_Ns (reset must remain asserted until ACK'd here with 0) |
| `0x0c` | REG | [ip_tx_stats](#24-ip_tx_stats) | TX stats from IP necessary to ensure clean IP boot-up |
| `0x10` | REG | [ip_rx_stats](#25-ip_rx_stats) | RX stats from IP necessary to ensure clean IP boot-up |
| `0x14` | REG | [data_path_ctrl](#26-data_path_ctrl) | Control reg for interface to/from Ethernet MAC |
| `0x18` | REG | [avl_bus_ctrl](#27-avl_bus_ctrl) | Control reg for Avalon bus to/from Ethernet MAC |
| `0x1c` | REG | [xcvr_regs_ctrl](#28-xcvr_regs_ctrl) | Control over AXI bus connected to the XCVR register interfaces |

## 2. Register description

### 2.1. ip_resets.ResetControl

<table>
<tr><td><b>HW address:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>ip_resets_ResetControl</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>ip_resets.ResetControl</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Controls Reset for a Reset Domain.  Each bit indicates a different staged reset domain

<table>
  <tr>
    <td><b>15</b></td>
    <td><b>14</b></td>
    <td><b>13</b></td>
    <td><b>12</b></td>
    <td><b>11</b></td>
    <td><b>10</b></td>
    <td><b>9</b></td>
    <td><b>8</b></td>
  </tr>
  <tr>
    <td>R15</td>
    <td>R14</td>
    <td>R13</td>
    <td>R12</td>
    <td>R11</td>
    <td>R10</td>
    <td>R9</td>
    <td>R8</td>
  </tr>
  <tr>
    <td><b>7</b></td>
    <td><b>6</b></td>
    <td><b>5</b></td>
    <td><b>4</b></td>
    <td><b>3</b></td>
    <td><b>2</b></td>
    <td><b>1</b></td>
    <td><b>0</b></td>
  </tr>
  <tr>
    <td>R7</td>
    <td>R6</td>
    <td>R5</td>
    <td>R4</td>
    <td>R3</td>
    <td>R2</td>
    <td>R1</td>
    <td>R0</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | R0 | Negative asserted Reset, set to '0' to reset a domain, set to '1' to release reset |
| 1 | R1 | Negative asserted Reset, set to '0' to reset a domain, set to '1' to release reset |
| 2 | R2 | Negative asserted Reset, set to '0' to reset a domain, set to '1' to release reset |
| 3 | R3 | Negative asserted Reset, set to '0' to reset a domain, set to '1' to release reset |
| 4 | R4 | RNegative asserted Reset, set to '0' to reset a domain, set to '1' to release reset |
| 5 | R5 | Negative asserted Reset, set to '0' to reset a domain, set to '1' to release reset |
| 6 | R6 | Negative asserted Reset, set to '0' to reset a domain, set to '1' to release reset |
| 7 | R7 | Negative asserted Reset, set to '0' to reset a domain, set to '1' to release reset |
| 8 | R8 | Negative asserted Reset, set to '0' to reset a domain, set to '1' to release reset |
| 9 | R9 | Negative asserted Reset, set to '0' to reset a domain, set to '1' to release reset |
| 10 | R10 | Negative asserted Reset, set to '0' to reset a domain, set to '1' to release reset |
| 11 | R11 | Negative asserted Reset, set to '0' to reset a domain, set to '1' to release reset |
| 12 | R12 | Negative asserted Reset, set to '0' to reset a domain, set to '1' to release reset |
| 13 | R13 | Negative asserted Reset, set to '0' to reset a domain, set to '1' to release reset |
| 14 | R14 | Negative asserted Reset, set to '0' to reset a domain, set to '1' to release reset |
| 15 | R15 | Negative asserted Reset, set to '0' to reset a domain, set to '1' to release reset |

### 2.2. ip_resets.ResetStatus

<table>
<tr><td><b>HW address:</b></td><td><code>0x4</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x4</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>ip_resets_ResetStatus</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>ip_resets.ResetStatus</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Indicates the current Status of Reset

<table>
  <tr>
    <td><b>15</b></td>
    <td><b>14</b></td>
    <td><b>13</b></td>
    <td><b>12</b></td>
    <td><b>11</b></td>
    <td><b>10</b></td>
    <td><b>9</b></td>
    <td><b>8</b></td>
  </tr>
  <tr>
    <td>R15</td>
    <td>R14</td>
    <td>R13</td>
    <td>R12</td>
    <td>R11</td>
    <td>R10</td>
    <td>R9</td>
    <td>R8</td>
  </tr>
  <tr>
    <td><b>7</b></td>
    <td><b>6</b></td>
    <td><b>5</b></td>
    <td><b>4</b></td>
    <td><b>3</b></td>
    <td><b>2</b></td>
    <td><b>1</b></td>
    <td><b>0</b></td>
  </tr>
  <tr>
    <td>R7</td>
    <td>R6</td>
    <td>R5</td>
    <td>R4</td>
    <td>R3</td>
    <td>R2</td>
    <td>R1</td>
    <td>R0</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | R0 | Postive Asserted Reset Status '1' indicates reset is asserted, '0' indicates reset is not asserted |
| 1 | R1 | Postive Asserted Reset Status'1' indicates reset is asserted, '0' indicates reset is not asserted |
| 2 | R2 | Postive Asserted Reset Status '1' indicates reset is asserted, '0' indicates reset is not asserted |
| 3 | R3 | Postive Asserted Reset Status '1' indicates reset is asserted, '0' indicates reset is not asserted |
| 4 | R4 | Postive Asserted Reset Status '1' indicates reset is asserted, '0' indicates reset is not asserted |
| 5 | R5 | Postive Asserted Reset Status '1' indicates reset is asserted, '0' indicates reset is not asserted |
| 6 | R6 | Postive Asserted Reset Status '1' indicates reset is asserted, '0' indicates reset is not asserted |
| 7 | R7 | Postive Asserted Reset Status '1' indicates reset is asserted, '0' indicates reset is not asserted |
| 8 | R8 | Postive Asserted Reset Status '1' indicates reset is asserted, '0' indicates reset is not asserted |
| 9 | R9 | Postive Asserted Reset Status '1' indicates reset is asserted, '0' indicates reset is not asserted |
| 10 | R10 | Postive Asserted Reset Status '1' indicates reset is asserted, '0' indicates reset is not asserted |
| 11 | R11 | Postive Asserted Reset Status '1' indicates reset is asserted, '0' indicates reset is not asserted |
| 12 | R12 | Postive Asserted Reset Status '1' indicates reset is asserted, '0' indicates reset is not asserted |
| 13 | R13 | Postive Asserted Reset Status '1' indicates reset is asserted, '0' indicates reset is not asserted |
| 14 | R14 | Postive Asserted Reset Status '1' indicates reset is asserted, '0' indicates reset is not asserted |
| 15 | R15 | Postive Asserted Reset Status '1' indicates reset is asserted, '0' indicates reset is not asserted |

### 2.3. ip_reset_acks

<table>
<tr><td><b>HW address:</b></td><td><code>0x8</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x8</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>ip_reset_acks</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>ip_reset_acks</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

IP reset ACK_Ns (reset must remain asserted until ACK'd here with 0)

<table>
  <tr>
    <td><b>31</b></td>
    <td><b>30</b></td>
    <td><b>29</b></td>
    <td><b>28</b></td>
    <td><b>27</b></td>
    <td><b>26</b></td>
    <td><b>25</b></td>
    <td><b>24</b></td>
  </tr>
  <tr>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
  </tr>
  <tr>
    <td><b>23</b></td>
    <td><b>22</b></td>
    <td><b>21</b></td>
    <td><b>20</b></td>
    <td><b>19</b></td>
    <td><b>18</b></td>
    <td><b>17</b></td>
    <td><b>16</b></td>
  </tr>
  <tr>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
  </tr>
  <tr>
    <td><b>15</b></td>
    <td><b>14</b></td>
    <td><b>13</b></td>
    <td><b>12</b></td>
    <td><b>11</b></td>
    <td><b>10</b></td>
    <td><b>9</b></td>
    <td><b>8</b></td>
  </tr>
  <tr>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
  </tr>
  <tr>
    <td><b>7</b></td>
    <td><b>6</b></td>
    <td><b>5</b></td>
    <td><b>4</b></td>
    <td><b>3</b></td>
    <td><b>2</b></td>
    <td><b>1</b></td>
    <td><b>0</b></td>
  </tr>
  <tr>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>rx_rst_ack_n</td>
    <td>tx_rst_ack_n</td>
    <td>rst_ack_n</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | rst_ack_n | global IP reset ACK_N |
| 1 | tx_rst_ack_n | TX reset ACK_N |
| 2 | rx_rst_ack_n | RX reset ACK_N |

### 2.4. ip_tx_stats

<table>
<tr><td><b>HW address:</b></td><td><code>0xc</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0xc</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>ip_tx_stats</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>ip_tx_stats</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

TX stats from IP necessary to ensure clean IP boot-up

<table>
  <tr>
    <td><b>31</b></td>
    <td><b>30</b></td>
    <td><b>29</b></td>
    <td><b>28</b></td>
    <td><b>27</b></td>
    <td><b>26</b></td>
    <td><b>25</b></td>
    <td><b>24</b></td>
  </tr>
  <tr>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
  </tr>
  <tr>
    <td><b>23</b></td>
    <td><b>22</b></td>
    <td><b>21</b></td>
    <td><b>20</b></td>
    <td><b>19</b></td>
    <td><b>18</b></td>
    <td><b>17</b></td>
    <td><b>16</b></td>
  </tr>
  <tr>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
  </tr>
  <tr>
    <td><b>15</b></td>
    <td><b>14</b></td>
    <td><b>13</b></td>
    <td><b>12</b></td>
    <td><b>11</b></td>
    <td><b>10</b></td>
    <td><b>9</b></td>
    <td><b>8</b></td>
  </tr>
  <tr>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
  </tr>
  <tr>
    <td><b>7</b></td>
    <td><b>6</b></td>
    <td><b>5</b></td>
    <td><b>4</b></td>
    <td><b>3</b></td>
    <td><b>2</b></td>
    <td><b>1</b></td>
    <td><b>0</b></td>
  </tr>
  <tr>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>tx_lanes_stable</td>
    <td>tx_pll_locked</td>
    <td>sys_pll_locked</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | sys_pll_locked | System PLL Locked |
| 1 | tx_pll_locked | TX PLL Locked |
| 2 | tx_lanes_stable | TX Lanes Stable |

### 2.5. ip_rx_stats

<table>
<tr><td><b>HW address:</b></td><td><code>0x10</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x10</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>ip_rx_stats</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>ip_rx_stats</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

RX stats from IP necessary to ensure clean IP boot-up

<table>
  <tr>
    <td><b>31</b></td>
    <td><b>30</b></td>
    <td><b>29</b></td>
    <td><b>28</b></td>
    <td><b>27</b></td>
    <td><b>26</b></td>
    <td><b>25</b></td>
    <td><b>24</b></td>
  </tr>
  <tr>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
  </tr>
  <tr>
    <td><b>23</b></td>
    <td><b>22</b></td>
    <td><b>21</b></td>
    <td><b>20</b></td>
    <td><b>19</b></td>
    <td><b>18</b></td>
    <td><b>17</b></td>
    <td><b>16</b></td>
  </tr>
  <tr>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
  </tr>
  <tr>
    <td><b>15</b></td>
    <td><b>14</b></td>
    <td><b>13</b></td>
    <td><b>12</b></td>
    <td><b>11</b></td>
    <td><b>10</b></td>
    <td><b>9</b></td>
    <td><b>8</b></td>
  </tr>
  <tr>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
  </tr>
  <tr>
    <td><b>7</b></td>
    <td><b>6</b></td>
    <td><b>5</b></td>
    <td><b>4</b></td>
    <td><b>3</b></td>
    <td><b>2</b></td>
    <td><b>1</b></td>
    <td><b>0</b></td>
  </tr>
  <tr>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>rx_pcs_ready</td>
    <td>rx_pcs_fully_aligned</td>
    <td>rx_am_lock</td>
    <td>rx_block_lock</td>
    <td>rx_cdr_pll_locked</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | rx_cdr_pll_locked | RX CDR PLL Locked |
| 1 | rx_block_lock | RX Block Locked |
| 2 | rx_am_lock | RX AM Locked |
| 3 | rx_pcs_fully_aligned | RX PCS fully aligned |
| 4 | rx_pcs_ready | RX PCS Ready |

### 2.6. data_path_ctrl

<table>
<tr><td><b>HW address:</b></td><td><code>0x14</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x14</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>data_path_ctrl</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>data_path_ctrl</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Control reg for interface to/from Ethernet MAC

<table>
  <tr>
    <td><b>31</b></td>
    <td><b>30</b></td>
    <td><b>29</b></td>
    <td><b>28</b></td>
    <td><b>27</b></td>
    <td><b>26</b></td>
    <td><b>25</b></td>
    <td><b>24</b></td>
  </tr>
  <tr>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
  </tr>
  <tr>
    <td><b>23</b></td>
    <td><b>22</b></td>
    <td><b>21</b></td>
    <td><b>20</b></td>
    <td><b>19</b></td>
    <td><b>18</b></td>
    <td><b>17</b></td>
    <td><b>16</b></td>
  </tr>
  <tr>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
  </tr>
  <tr>
    <td><b>15</b></td>
    <td><b>14</b></td>
    <td><b>13</b></td>
    <td><b>12</b></td>
    <td><b>11</b></td>
    <td><b>10</b></td>
    <td><b>9</b></td>
    <td><b>8</b></td>
  </tr>
  <tr>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
  </tr>
  <tr>
    <td><b>7</b></td>
    <td><b>6</b></td>
    <td><b>5</b></td>
    <td><b>4</b></td>
    <td><b>3</b></td>
    <td><b>2</b></td>
    <td><b>1</b></td>
    <td><b>0</b></td>
  </tr>
  <tr>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>rx_data_path_en</td>
    <td>tx_data_path_en</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | tx_data_path_en | Allow FPGA to send packets to the Ethernet MAC's TX interface |
| 1 | rx_data_path_en | Allow FPGA to send packets to the Ethernet MAC's RX interface |

### 2.7. avl_bus_ctrl

<table>
<tr><td><b>HW address:</b></td><td><code>0x18</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x18</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>avl_bus_ctrl</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>avl_bus_ctrl</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Control reg for Avalon bus to/from Ethernet MAC

<table>
  <tr>
    <td><b>31</b></td>
    <td><b>30</b></td>
    <td><b>29</b></td>
    <td><b>28</b></td>
    <td><b>27</b></td>
    <td><b>26</b></td>
    <td><b>25</b></td>
    <td><b>24</b></td>
  </tr>
  <tr>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
  </tr>
  <tr>
    <td><b>23</b></td>
    <td><b>22</b></td>
    <td><b>21</b></td>
    <td><b>20</b></td>
    <td><b>19</b></td>
    <td><b>18</b></td>
    <td><b>17</b></td>
    <td><b>16</b></td>
  </tr>
  <tr>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
  </tr>
  <tr>
    <td><b>15</b></td>
    <td><b>14</b></td>
    <td><b>13</b></td>
    <td><b>12</b></td>
    <td><b>11</b></td>
    <td><b>10</b></td>
    <td><b>9</b></td>
    <td><b>8</b></td>
  </tr>
  <tr>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
  </tr>
  <tr>
    <td><b>7</b></td>
    <td><b>6</b></td>
    <td><b>5</b></td>
    <td><b>4</b></td>
    <td><b>3</b></td>
    <td><b>2</b></td>
    <td><b>1</b></td>
    <td><b>0</b></td>
  </tr>
  <tr>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>avl_byte_en_inv</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | avl_byte_en_inv | Invert Avalon bus byte enable polarity |

### 2.8. xcvr_regs_ctrl

<table>
<tr><td><b>HW address:</b></td><td><code>0x1c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>xcvr_regs_ctrl</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>xcvr_regs_ctrl</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Control over AXI bus connected to the XCVR register interfaces

<table>
  <tr>
    <td><b>31</b></td>
    <td><b>30</b></td>
    <td><b>29</b></td>
    <td><b>28</b></td>
    <td><b>27</b></td>
    <td><b>26</b></td>
    <td><b>25</b></td>
    <td><b>24</b></td>
  </tr>
  <tr>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
  </tr>
  <tr>
    <td><b>23</b></td>
    <td><b>22</b></td>
    <td><b>21</b></td>
    <td><b>20</b></td>
    <td><b>19</b></td>
    <td><b>18</b></td>
    <td><b>17</b></td>
    <td><b>16</b></td>
  </tr>
  <tr>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
  </tr>
  <tr>
    <td><b>15</b></td>
    <td><b>14</b></td>
    <td><b>13</b></td>
    <td><b>12</b></td>
    <td><b>11</b></td>
    <td><b>10</b></td>
    <td><b>9</b></td>
    <td><b>8</b></td>
  </tr>
  <tr>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
  </tr>
  <tr>
    <td><b>7</b></td>
    <td><b>6</b></td>
    <td><b>5</b></td>
    <td><b>4</b></td>
    <td><b>3</b></td>
    <td><b>2</b></td>
    <td><b>1</b></td>
    <td><b>0</b></td>
  </tr>
  <tr>
    <td colspan="4" align="center">avl_addr_ext[3:0]</td>
    <td colspan="4" align="center">xcvr_select[3:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 3:0 | xcvr_select | Select which XCVR to connect the AXI bus to |
| 7:4 | avl_addr_ext | There aren't enough address bits to properly include the XCVR address space into the current design |

