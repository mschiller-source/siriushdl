# aximm_datacollector_ddr

## 1. Memory map summary

| HW address | Type | Name | Description |
| --- | --- | --- | --- |
| `0x00-0x07` | SUBMAP | DataCollector_Reset | Bit0 is Jesd204 Reset, Bit1 is DSP Clock Domain, Bit2 is JESDPLL Reset, Bit3 is JESD Reset |
| `0x00` | REG | [DataCollector_Reset.ResetControl](#21-datacollector_resetresetcontrol) | Controls Reset for a Reset Domain.  Each bit indicates a different staged reset domain |
| `0x04` | REG | [DataCollector_Reset.ResetStatus](#22-datacollector_resetresetstatus) | Indicates the current Status of Reset |
| `0x20-0x3f` | SUBMAP | AXIS_MM_I | Implement MM controller for I channel |
| `0x20` | REG | [AXIS_MM_I.CMD_CONTROL](#23-axis_mm_icmd_control) | Controls the AXI Write mechanism write 0x26xxxxxx to abort the current cmd |
| `0x24` | REG | [AXIS_MM_I.Reserved0](#24-axis_mm_ireserved0) | Unused Register0 |
| `0x28` | REG | [AXIS_MM_I.Reserved1](#25-axis_mm_ireserved1) | Unused Register1 |
| `0x2c` | REG | [AXIS_MM_I.Reserved2](#26-axis_mm_ireserved2) | Unused Register2 |
| `0x30` | REG | [AXIS_MM_I.CMD_ADDR](#27-axis_mm_icmd_addr) | Starting address for a command when idle, when busy, next address to write. |
| `0x38` | REG | [AXIS_MM_I.CMD_LEN](#28-axis_mm_icmd_len) | Transfer Writes in Bytes |
| `0x40-0x5f` | SUBMAP | AXIS_MM_Q | Implement MM controller for Q channel |
| `0x40` | REG | [AXIS_MM_Q.CMD_CONTROL](#29-axis_mm_qcmd_control) | Controls the AXI Write mechanism write 0x26xxxxxx to abort the current cmd |
| `0x44` | REG | [AXIS_MM_Q.Reserved0](#210-axis_mm_qreserved0) | Unused Register0 |
| `0x48` | REG | [AXIS_MM_Q.Reserved1](#211-axis_mm_qreserved1) | Unused Register1 |
| `0x4c` | REG | [AXIS_MM_Q.Reserved2](#212-axis_mm_qreserved2) | Unused Register2 |
| `0x50` | REG | [AXIS_MM_Q.CMD_ADDR](#213-axis_mm_qcmd_addr) | Starting address for a command when idle, when busy, next address to write. |
| `0x58` | REG | [AXIS_MM_Q.CMD_LEN](#214-axis_mm_qcmd_len) | Transfer Writes in Bytes |
| `0x60-0x9f` | REPEAT | HostDataR |  |
| `0x60-0x63` | BLOCK | HostDataR.0 |  |
| `0x60` | REG | [HostDataR.0.HostReadData](#215-hostdatar0hostreaddata) | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |
| `0x64-0x67` | BLOCK | HostDataR.1 |  |
| `0x64` | REG | [HostDataR.1.HostReadData](#216-hostdatar1hostreaddata) | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |
| `0x68-0x6b` | BLOCK | HostDataR.2 |  |
| `0x68` | REG | [HostDataR.2.HostReadData](#217-hostdatar2hostreaddata) | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |
| `0x6c-0x6f` | BLOCK | HostDataR.3 |  |
| `0x6c` | REG | [HostDataR.3.HostReadData](#218-hostdatar3hostreaddata) | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |
| `0x70-0x73` | BLOCK | HostDataR.4 |  |
| `0x70` | REG | [HostDataR.4.HostReadData](#219-hostdatar4hostreaddata) | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |
| `0x74-0x77` | BLOCK | HostDataR.5 |  |
| `0x74` | REG | [HostDataR.5.HostReadData](#220-hostdatar5hostreaddata) | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |
| `0x78-0x7b` | BLOCK | HostDataR.6 |  |
| `0x78` | REG | [HostDataR.6.HostReadData](#221-hostdatar6hostreaddata) | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |
| `0x7c-0x7f` | BLOCK | HostDataR.7 |  |
| `0x7c` | REG | [HostDataR.7.HostReadData](#222-hostdatar7hostreaddata) | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |
| `0x80-0x83` | BLOCK | HostDataR.8 |  |
| `0x80` | REG | [HostDataR.8.HostReadData](#223-hostdatar8hostreaddata) | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |
| `0x84-0x87` | BLOCK | HostDataR.9 |  |
| `0x84` | REG | [HostDataR.9.HostReadData](#224-hostdatar9hostreaddata) | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |
| `0x88-0x8b` | BLOCK | HostDataR.10 |  |
| `0x88` | REG | [HostDataR.10.HostReadData](#225-hostdatar10hostreaddata) | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |
| `0x8c-0x8f` | BLOCK | HostDataR.11 |  |
| `0x8c` | REG | [HostDataR.11.HostReadData](#226-hostdatar11hostreaddata) | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |
| `0x90-0x93` | BLOCK | HostDataR.12 |  |
| `0x90` | REG | [HostDataR.12.HostReadData](#227-hostdatar12hostreaddata) | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |
| `0x94-0x97` | BLOCK | HostDataR.13 |  |
| `0x94` | REG | [HostDataR.13.HostReadData](#228-hostdatar13hostreaddata) | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |
| `0x98-0x9b` | BLOCK | HostDataR.14 |  |
| `0x98` | REG | [HostDataR.14.HostReadData](#229-hostdatar14hostreaddata) | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |
| `0x9c-0x9f` | BLOCK | HostDataR.15 |  |
| `0x9c` | REG | [HostDataR.15.HostReadData](#230-hostdatar15hostreaddata) | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |
| `0xa0-0xdf` | REPEAT | HostDataW |  |
| `0xa0-0xa3` | BLOCK | HostDataW.0 |  |
| `0xa0` | REG | [HostDataW.0.HostWriteData](#231-hostdataw0hostwritedata) | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |
| `0xa4-0xa7` | BLOCK | HostDataW.1 |  |
| `0xa4` | REG | [HostDataW.1.HostWriteData](#232-hostdataw1hostwritedata) | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |
| `0xa8-0xab` | BLOCK | HostDataW.2 |  |
| `0xa8` | REG | [HostDataW.2.HostWriteData](#233-hostdataw2hostwritedata) | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |
| `0xac-0xaf` | BLOCK | HostDataW.3 |  |
| `0xac` | REG | [HostDataW.3.HostWriteData](#234-hostdataw3hostwritedata) | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |
| `0xb0-0xb3` | BLOCK | HostDataW.4 |  |
| `0xb0` | REG | [HostDataW.4.HostWriteData](#235-hostdataw4hostwritedata) | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |
| `0xb4-0xb7` | BLOCK | HostDataW.5 |  |
| `0xb4` | REG | [HostDataW.5.HostWriteData](#236-hostdataw5hostwritedata) | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |
| `0xb8-0xbb` | BLOCK | HostDataW.6 |  |
| `0xb8` | REG | [HostDataW.6.HostWriteData](#237-hostdataw6hostwritedata) | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |
| `0xbc-0xbf` | BLOCK | HostDataW.7 |  |
| `0xbc` | REG | [HostDataW.7.HostWriteData](#238-hostdataw7hostwritedata) | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |
| `0xc0-0xc3` | BLOCK | HostDataW.8 |  |
| `0xc0` | REG | [HostDataW.8.HostWriteData](#239-hostdataw8hostwritedata) | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |
| `0xc4-0xc7` | BLOCK | HostDataW.9 |  |
| `0xc4` | REG | [HostDataW.9.HostWriteData](#240-hostdataw9hostwritedata) | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |
| `0xc8-0xcb` | BLOCK | HostDataW.10 |  |
| `0xc8` | REG | [HostDataW.10.HostWriteData](#241-hostdataw10hostwritedata) | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |
| `0xcc-0xcf` | BLOCK | HostDataW.11 |  |
| `0xcc` | REG | [HostDataW.11.HostWriteData](#242-hostdataw11hostwritedata) | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |
| `0xd0-0xd3` | BLOCK | HostDataW.12 |  |
| `0xd0` | REG | [HostDataW.12.HostWriteData](#243-hostdataw12hostwritedata) | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |
| `0xd4-0xd7` | BLOCK | HostDataW.13 |  |
| `0xd4` | REG | [HostDataW.13.HostWriteData](#244-hostdataw13hostwritedata) | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |
| `0xd8-0xdb` | BLOCK | HostDataW.14 |  |
| `0xd8` | REG | [HostDataW.14.HostWriteData](#245-hostdataw14hostwritedata) | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |
| `0xdc-0xdf` | BLOCK | HostDataW.15 |  |
| `0xdc` | REG | [HostDataW.15.HostWriteData](#246-hostdataw15hostwritedata) | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |
| `0xe0` | REG | [HostCtrl0](#247-hostctrl0) | Executes a transaction |
| `0xe4` | REG | [HostCtrl1](#248-hostctrl1) | Executes a transaction |
| `0xe8` | REG | [MuxCtrl](#249-muxctrl) | Executes a transaction |
| `0xec` | REG | [dc_errors](#250-dc_errors) | Error Flags and status monitors for the data collector |

## 2. Register description

### 2.1. DataCollector_Reset.ResetControl

<table>
<tr><td><b>HW address:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>DataCollector_Reset_ResetControl</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>DataCollector_Reset.ResetControl</code></td></tr>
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

### 2.2. DataCollector_Reset.ResetStatus

<table>
<tr><td><b>HW address:</b></td><td><code>0x4</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x4</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>DataCollector_Reset_ResetStatus</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>DataCollector_Reset.ResetStatus</code></td></tr>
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

### 2.3. AXIS_MM_I.CMD_CONTROL

<table>
<tr><td><b>HW address:</b></td><td><code>0x20</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>AXIS_MM_I_CMD_CONTROL</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>AXIS_MM_I.CMD_CONTROL</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Controls the AXI Write mechanism write 0x26xxxxxx to abort the current cmd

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
    <td>r_busy</td>
    <td>r_err</td>
    <td>r_complete</td>
    <td>r_continuous</td>
    <td>r_increment_n</td>
    <td>tlast_syncd_n</td>
    <td>Decode_Error</td>
    <td>Slave_Error</td>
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
    <td>Overflow_Error</td>
    <td>Abort_in_Progress</td>
    <td>-</td>
    <td colspan="5" align="center">LGFIFO_SIZE[4:0]</td>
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
    <td>-</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31 | r_busy | True if the core is in the middle of a transaction.  Set this bit to one to begin a transaction. |
| 30 | r_err | True if the core has detected an error, such as FIFO overflow while writing, or FIFO overflow in continuous mode. Writing a '1' to this bit while the core is idle will clear it.  New transfers will not start until this bit is cleared. |
| 29 | r_complete | True if the transaction has completed, whether normally or abnormally (error or abort). Any write to the CMD_CONTROL register will clear this flag. |
| 28 | r_continuous | Normally the FIFO gets cleared and reset between operations. However, if you set r_continuous, the core will then expectt a second operation to take place following the first one. In this case, the FIFO doesn't get cleared.  However, if the FIFO fills and the incoming data is both valid and changing, the r_err flag will be set. |
| 27 | r_increment_n | If clear, the core writes to subsequent and incrementing addresses--the normal copy to memory case.  If !r_increment is set, the core writes to the same address throughout the transaction.  This is useful if you want to copy data to a FIFO or other device living at a single address in the memory map. Writes to CMD_CONTROL while the core is idle will adjust this bit. |
| 26 | tlast_syncd_n | Read only status indicator.  Reads 0 if OPT_TLAST_SYNC isn't set.  If OPT_TLAST_SYNC is set, then this bit indicates whether or not the memory transfer is currently aligned with any stream packets, or whether it is out of synchronization and waiting to sync with the incoming stream.  If the IP is out of alignment and OPT_TLAST_SYNC is set, then the core will synchronize itself automatically by holding TREADY high and ignoring data until the first sample after TLAST. |
| 25 | Decode_Error | Read only bit.  True following any AXI decode error.  This will also set the error bit.  When the error bit is cleared, this bit will be automatically cleared as well. |
| 24 | Slave_Error | Read only bit.  True following any AXI slave error.  This will also set the error bit.  When the error bit is cleared, this bit will be automatically cleared as well. |
| 23 | Overflow_Error | Read only bit.  True following any AXI stream overflow.  As with the other two error code bits, this one will also set the error bit.  It will also be cleared whenever the error bit is cleared. |
| 22 | Abort_in_Progress | Read only bit.  This bit will be true following any abort until the bus transactions complete.  Self-clearing. |
| 20:16 | LGFIFO_SIZE | Size of the FIFO |

### 2.4. AXIS_MM_I.Reserved0

<table>
<tr><td><b>HW address:</b></td><td><code>0x24</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x4</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>AXIS_MM_I_Reserved0</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>AXIS_MM_I.Reserved0</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Unused Register0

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
    <td colspan="8" align="center">Reserved0[31:24]</td>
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
    <td colspan="8" align="center">Reserved0[23:16]</td>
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
    <td colspan="8" align="center">Reserved0[15:8]</td>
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
    <td colspan="8" align="center">Reserved0[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | Reserved0 | Unused Register0 |

### 2.5. AXIS_MM_I.Reserved1

<table>
<tr><td><b>HW address:</b></td><td><code>0x28</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x8</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>AXIS_MM_I_Reserved1</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>AXIS_MM_I.Reserved1</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Unused Register1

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
    <td colspan="8" align="center">Reserved1[31:24]</td>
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
    <td colspan="8" align="center">Reserved1[23:16]</td>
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
    <td colspan="8" align="center">Reserved1[15:8]</td>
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
    <td colspan="8" align="center">Reserved1[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | Reserved1 | Unused Register1 |

### 2.6. AXIS_MM_I.Reserved2

<table>
<tr><td><b>HW address:</b></td><td><code>0x2c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0xc</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>AXIS_MM_I_Reserved2</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>AXIS_MM_I.Reserved2</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Unused Register2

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
    <td colspan="8" align="center">Reserved2[31:24]</td>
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
    <td colspan="8" align="center">Reserved2[23:16]</td>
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
    <td colspan="8" align="center">Reserved2[15:8]</td>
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
    <td colspan="8" align="center">Reserved2[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | Reserved2 | Unused Register2 |

### 2.7. AXIS_MM_I.CMD_ADDR

<table>
<tr><td><b>HW address:</b></td><td><code>0x30</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x10</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>AXIS_MM_I_CMD_ADDR</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>AXIS_MM_I.CMD_ADDR</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Starting address for a command when idle, when busy, next address to write.

<table>
  <tr>
    <td><b>63</b></td>
    <td><b>62</b></td>
    <td><b>61</b></td>
    <td><b>60</b></td>
    <td><b>59</b></td>
    <td><b>58</b></td>
    <td><b>57</b></td>
    <td><b>56</b></td>
  </tr>
  <tr>
    <td colspan="8" align="center">CMD_ADDR[63:56]</td>
  </tr>
  <tr>
    <td><b>55</b></td>
    <td><b>54</b></td>
    <td><b>53</b></td>
    <td><b>52</b></td>
    <td><b>51</b></td>
    <td><b>50</b></td>
    <td><b>49</b></td>
    <td><b>48</b></td>
  </tr>
  <tr>
    <td colspan="8" align="center">CMD_ADDR[55:48]</td>
  </tr>
  <tr>
    <td><b>47</b></td>
    <td><b>46</b></td>
    <td><b>45</b></td>
    <td><b>44</b></td>
    <td><b>43</b></td>
    <td><b>42</b></td>
    <td><b>41</b></td>
    <td><b>40</b></td>
  </tr>
  <tr>
    <td colspan="8" align="center">CMD_ADDR[47:40]</td>
  </tr>
  <tr>
    <td><b>39</b></td>
    <td><b>38</b></td>
    <td><b>37</b></td>
    <td><b>36</b></td>
    <td><b>35</b></td>
    <td><b>34</b></td>
    <td><b>33</b></td>
    <td><b>32</b></td>
  </tr>
  <tr>
    <td colspan="8" align="center">CMD_ADDR[39:32]</td>
  </tr>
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
    <td colspan="8" align="center">CMD_ADDR[31:24]</td>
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
    <td colspan="8" align="center">CMD_ADDR[23:16]</td>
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
    <td colspan="8" align="center">CMD_ADDR[15:8]</td>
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
    <td colspan="8" align="center">CMD_ADDR[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 63:0 | CMD_ADDR | Starting address for a command when idle, when busy, next address to write. |

### 2.8. AXIS_MM_I.CMD_LEN

<table>
<tr><td><b>HW address:</b></td><td><code>0x38</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x18</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>AXIS_MM_I_CMD_LEN</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>AXIS_MM_I.CMD_LEN</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Transfer Writes in Bytes

<table>
  <tr>
    <td><b>63</b></td>
    <td><b>62</b></td>
    <td><b>61</b></td>
    <td><b>60</b></td>
    <td><b>59</b></td>
    <td><b>58</b></td>
    <td><b>57</b></td>
    <td><b>56</b></td>
  </tr>
  <tr>
    <td colspan="8" align="center">CMD_LEN[63:56]</td>
  </tr>
  <tr>
    <td><b>55</b></td>
    <td><b>54</b></td>
    <td><b>53</b></td>
    <td><b>52</b></td>
    <td><b>51</b></td>
    <td><b>50</b></td>
    <td><b>49</b></td>
    <td><b>48</b></td>
  </tr>
  <tr>
    <td colspan="8" align="center">CMD_LEN[55:48]</td>
  </tr>
  <tr>
    <td><b>47</b></td>
    <td><b>46</b></td>
    <td><b>45</b></td>
    <td><b>44</b></td>
    <td><b>43</b></td>
    <td><b>42</b></td>
    <td><b>41</b></td>
    <td><b>40</b></td>
  </tr>
  <tr>
    <td colspan="8" align="center">CMD_LEN[47:40]</td>
  </tr>
  <tr>
    <td><b>39</b></td>
    <td><b>38</b></td>
    <td><b>37</b></td>
    <td><b>36</b></td>
    <td><b>35</b></td>
    <td><b>34</b></td>
    <td><b>33</b></td>
    <td><b>32</b></td>
  </tr>
  <tr>
    <td colspan="8" align="center">CMD_LEN[39:32]</td>
  </tr>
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
    <td colspan="8" align="center">CMD_LEN[31:24]</td>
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
    <td colspan="8" align="center">CMD_LEN[23:16]</td>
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
    <td colspan="8" align="center">CMD_LEN[15:8]</td>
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
    <td colspan="8" align="center">CMD_LEN[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 63:0 | CMD_LEN | Transfer Writes in Bytes |

### 2.9. AXIS_MM_Q.CMD_CONTROL

<table>
<tr><td><b>HW address:</b></td><td><code>0x40</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>AXIS_MM_Q_CMD_CONTROL</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>AXIS_MM_Q.CMD_CONTROL</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Controls the AXI Write mechanism write 0x26xxxxxx to abort the current cmd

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
    <td>r_busy</td>
    <td>r_err</td>
    <td>r_complete</td>
    <td>r_continuous</td>
    <td>r_increment_n</td>
    <td>tlast_syncd_n</td>
    <td>Decode_Error</td>
    <td>Slave_Error</td>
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
    <td>Overflow_Error</td>
    <td>Abort_in_Progress</td>
    <td>-</td>
    <td colspan="5" align="center">LGFIFO_SIZE[4:0]</td>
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
    <td>-</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31 | r_busy | True if the core is in the middle of a transaction.  Set this bit to one to begin a transaction. |
| 30 | r_err | True if the core has detected an error, such as FIFO overflow while writing, or FIFO overflow in continuous mode. Writing a '1' to this bit while the core is idle will clear it.  New transfers will not start until this bit is cleared. |
| 29 | r_complete | True if the transaction has completed, whether normally or abnormally (error or abort). Any write to the CMD_CONTROL register will clear this flag. |
| 28 | r_continuous | Normally the FIFO gets cleared and reset between operations. However, if you set r_continuous, the core will then expectt a second operation to take place following the first one. In this case, the FIFO doesn't get cleared.  However, if the FIFO fills and the incoming data is both valid and changing, the r_err flag will be set. |
| 27 | r_increment_n | If clear, the core writes to subsequent and incrementing addresses--the normal copy to memory case.  If !r_increment is set, the core writes to the same address throughout the transaction.  This is useful if you want to copy data to a FIFO or other device living at a single address in the memory map. Writes to CMD_CONTROL while the core is idle will adjust this bit. |
| 26 | tlast_syncd_n | Read only status indicator.  Reads 0 if OPT_TLAST_SYNC isn't set.  If OPT_TLAST_SYNC is set, then this bit indicates whether or not the memory transfer is currently aligned with any stream packets, or whether it is out of synchronization and waiting to sync with the incoming stream.  If the IP is out of alignment and OPT_TLAST_SYNC is set, then the core will synchronize itself automatically by holding TREADY high and ignoring data until the first sample after TLAST. |
| 25 | Decode_Error | Read only bit.  True following any AXI decode error.  This will also set the error bit.  When the error bit is cleared, this bit will be automatically cleared as well. |
| 24 | Slave_Error | Read only bit.  True following any AXI slave error.  This will also set the error bit.  When the error bit is cleared, this bit will be automatically cleared as well. |
| 23 | Overflow_Error | Read only bit.  True following any AXI stream overflow.  As with the other two error code bits, this one will also set the error bit.  It will also be cleared whenever the error bit is cleared. |
| 22 | Abort_in_Progress | Read only bit.  This bit will be true following any abort until the bus transactions complete.  Self-clearing. |
| 20:16 | LGFIFO_SIZE | Size of the FIFO |

### 2.10. AXIS_MM_Q.Reserved0

<table>
<tr><td><b>HW address:</b></td><td><code>0x44</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x4</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>AXIS_MM_Q_Reserved0</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>AXIS_MM_Q.Reserved0</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Unused Register0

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
    <td colspan="8" align="center">Reserved0[31:24]</td>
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
    <td colspan="8" align="center">Reserved0[23:16]</td>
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
    <td colspan="8" align="center">Reserved0[15:8]</td>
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
    <td colspan="8" align="center">Reserved0[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | Reserved0 | Unused Register0 |

### 2.11. AXIS_MM_Q.Reserved1

<table>
<tr><td><b>HW address:</b></td><td><code>0x48</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x8</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>AXIS_MM_Q_Reserved1</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>AXIS_MM_Q.Reserved1</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Unused Register1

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
    <td colspan="8" align="center">Reserved1[31:24]</td>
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
    <td colspan="8" align="center">Reserved1[23:16]</td>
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
    <td colspan="8" align="center">Reserved1[15:8]</td>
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
    <td colspan="8" align="center">Reserved1[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | Reserved1 | Unused Register1 |

### 2.12. AXIS_MM_Q.Reserved2

<table>
<tr><td><b>HW address:</b></td><td><code>0x4c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0xc</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>AXIS_MM_Q_Reserved2</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>AXIS_MM_Q.Reserved2</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Unused Register2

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
    <td colspan="8" align="center">Reserved2[31:24]</td>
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
    <td colspan="8" align="center">Reserved2[23:16]</td>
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
    <td colspan="8" align="center">Reserved2[15:8]</td>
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
    <td colspan="8" align="center">Reserved2[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | Reserved2 | Unused Register2 |

### 2.13. AXIS_MM_Q.CMD_ADDR

<table>
<tr><td><b>HW address:</b></td><td><code>0x50</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x10</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>AXIS_MM_Q_CMD_ADDR</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>AXIS_MM_Q.CMD_ADDR</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Starting address for a command when idle, when busy, next address to write.

<table>
  <tr>
    <td><b>63</b></td>
    <td><b>62</b></td>
    <td><b>61</b></td>
    <td><b>60</b></td>
    <td><b>59</b></td>
    <td><b>58</b></td>
    <td><b>57</b></td>
    <td><b>56</b></td>
  </tr>
  <tr>
    <td colspan="8" align="center">CMD_ADDR[63:56]</td>
  </tr>
  <tr>
    <td><b>55</b></td>
    <td><b>54</b></td>
    <td><b>53</b></td>
    <td><b>52</b></td>
    <td><b>51</b></td>
    <td><b>50</b></td>
    <td><b>49</b></td>
    <td><b>48</b></td>
  </tr>
  <tr>
    <td colspan="8" align="center">CMD_ADDR[55:48]</td>
  </tr>
  <tr>
    <td><b>47</b></td>
    <td><b>46</b></td>
    <td><b>45</b></td>
    <td><b>44</b></td>
    <td><b>43</b></td>
    <td><b>42</b></td>
    <td><b>41</b></td>
    <td><b>40</b></td>
  </tr>
  <tr>
    <td colspan="8" align="center">CMD_ADDR[47:40]</td>
  </tr>
  <tr>
    <td><b>39</b></td>
    <td><b>38</b></td>
    <td><b>37</b></td>
    <td><b>36</b></td>
    <td><b>35</b></td>
    <td><b>34</b></td>
    <td><b>33</b></td>
    <td><b>32</b></td>
  </tr>
  <tr>
    <td colspan="8" align="center">CMD_ADDR[39:32]</td>
  </tr>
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
    <td colspan="8" align="center">CMD_ADDR[31:24]</td>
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
    <td colspan="8" align="center">CMD_ADDR[23:16]</td>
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
    <td colspan="8" align="center">CMD_ADDR[15:8]</td>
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
    <td colspan="8" align="center">CMD_ADDR[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 63:0 | CMD_ADDR | Starting address for a command when idle, when busy, next address to write. |

### 2.14. AXIS_MM_Q.CMD_LEN

<table>
<tr><td><b>HW address:</b></td><td><code>0x58</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x18</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>AXIS_MM_Q_CMD_LEN</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>AXIS_MM_Q.CMD_LEN</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Transfer Writes in Bytes

<table>
  <tr>
    <td><b>63</b></td>
    <td><b>62</b></td>
    <td><b>61</b></td>
    <td><b>60</b></td>
    <td><b>59</b></td>
    <td><b>58</b></td>
    <td><b>57</b></td>
    <td><b>56</b></td>
  </tr>
  <tr>
    <td colspan="8" align="center">CMD_LEN[63:56]</td>
  </tr>
  <tr>
    <td><b>55</b></td>
    <td><b>54</b></td>
    <td><b>53</b></td>
    <td><b>52</b></td>
    <td><b>51</b></td>
    <td><b>50</b></td>
    <td><b>49</b></td>
    <td><b>48</b></td>
  </tr>
  <tr>
    <td colspan="8" align="center">CMD_LEN[55:48]</td>
  </tr>
  <tr>
    <td><b>47</b></td>
    <td><b>46</b></td>
    <td><b>45</b></td>
    <td><b>44</b></td>
    <td><b>43</b></td>
    <td><b>42</b></td>
    <td><b>41</b></td>
    <td><b>40</b></td>
  </tr>
  <tr>
    <td colspan="8" align="center">CMD_LEN[47:40]</td>
  </tr>
  <tr>
    <td><b>39</b></td>
    <td><b>38</b></td>
    <td><b>37</b></td>
    <td><b>36</b></td>
    <td><b>35</b></td>
    <td><b>34</b></td>
    <td><b>33</b></td>
    <td><b>32</b></td>
  </tr>
  <tr>
    <td colspan="8" align="center">CMD_LEN[39:32]</td>
  </tr>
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
    <td colspan="8" align="center">CMD_LEN[31:24]</td>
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
    <td colspan="8" align="center">CMD_LEN[23:16]</td>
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
    <td colspan="8" align="center">CMD_LEN[15:8]</td>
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
    <td colspan="8" align="center">CMD_LEN[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 63:0 | CMD_LEN | Transfer Writes in Bytes |

### 2.15. HostDataR.0.HostReadData

<table>
<tr><td><b>HW address:</b></td><td><code>0x60</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>HostDataR_0_HostReadData</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>HostDataR.0.HostReadData</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32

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
    <td colspan="8" align="center">HostReadData[31:24]</td>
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
    <td colspan="8" align="center">HostReadData[23:16]</td>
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
    <td colspan="8" align="center">HostReadData[15:8]</td>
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
    <td colspan="8" align="center">HostReadData[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | HostReadData | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |

### 2.16. HostDataR.1.HostReadData

<table>
<tr><td><b>HW address:</b></td><td><code>0x64</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>HostDataR_1_HostReadData</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>HostDataR.1.HostReadData</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32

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
    <td colspan="8" align="center">HostReadData[31:24]</td>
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
    <td colspan="8" align="center">HostReadData[23:16]</td>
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
    <td colspan="8" align="center">HostReadData[15:8]</td>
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
    <td colspan="8" align="center">HostReadData[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | HostReadData | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |

### 2.17. HostDataR.2.HostReadData

<table>
<tr><td><b>HW address:</b></td><td><code>0x68</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>HostDataR_2_HostReadData</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>HostDataR.2.HostReadData</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32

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
    <td colspan="8" align="center">HostReadData[31:24]</td>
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
    <td colspan="8" align="center">HostReadData[23:16]</td>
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
    <td colspan="8" align="center">HostReadData[15:8]</td>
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
    <td colspan="8" align="center">HostReadData[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | HostReadData | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |

### 2.18. HostDataR.3.HostReadData

<table>
<tr><td><b>HW address:</b></td><td><code>0x6c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>HostDataR_3_HostReadData</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>HostDataR.3.HostReadData</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32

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
    <td colspan="8" align="center">HostReadData[31:24]</td>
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
    <td colspan="8" align="center">HostReadData[23:16]</td>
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
    <td colspan="8" align="center">HostReadData[15:8]</td>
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
    <td colspan="8" align="center">HostReadData[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | HostReadData | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |

### 2.19. HostDataR.4.HostReadData

<table>
<tr><td><b>HW address:</b></td><td><code>0x70</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>HostDataR_4_HostReadData</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>HostDataR.4.HostReadData</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32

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
    <td colspan="8" align="center">HostReadData[31:24]</td>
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
    <td colspan="8" align="center">HostReadData[23:16]</td>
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
    <td colspan="8" align="center">HostReadData[15:8]</td>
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
    <td colspan="8" align="center">HostReadData[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | HostReadData | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |

### 2.20. HostDataR.5.HostReadData

<table>
<tr><td><b>HW address:</b></td><td><code>0x74</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>HostDataR_5_HostReadData</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>HostDataR.5.HostReadData</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32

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
    <td colspan="8" align="center">HostReadData[31:24]</td>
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
    <td colspan="8" align="center">HostReadData[23:16]</td>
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
    <td colspan="8" align="center">HostReadData[15:8]</td>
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
    <td colspan="8" align="center">HostReadData[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | HostReadData | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |

### 2.21. HostDataR.6.HostReadData

<table>
<tr><td><b>HW address:</b></td><td><code>0x78</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>HostDataR_6_HostReadData</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>HostDataR.6.HostReadData</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32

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
    <td colspan="8" align="center">HostReadData[31:24]</td>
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
    <td colspan="8" align="center">HostReadData[23:16]</td>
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
    <td colspan="8" align="center">HostReadData[15:8]</td>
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
    <td colspan="8" align="center">HostReadData[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | HostReadData | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |

### 2.22. HostDataR.7.HostReadData

<table>
<tr><td><b>HW address:</b></td><td><code>0x7c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>HostDataR_7_HostReadData</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>HostDataR.7.HostReadData</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32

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
    <td colspan="8" align="center">HostReadData[31:24]</td>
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
    <td colspan="8" align="center">HostReadData[23:16]</td>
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
    <td colspan="8" align="center">HostReadData[15:8]</td>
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
    <td colspan="8" align="center">HostReadData[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | HostReadData | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |

### 2.23. HostDataR.8.HostReadData

<table>
<tr><td><b>HW address:</b></td><td><code>0x80</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>HostDataR_8_HostReadData</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>HostDataR.8.HostReadData</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32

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
    <td colspan="8" align="center">HostReadData[31:24]</td>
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
    <td colspan="8" align="center">HostReadData[23:16]</td>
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
    <td colspan="8" align="center">HostReadData[15:8]</td>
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
    <td colspan="8" align="center">HostReadData[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | HostReadData | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |

### 2.24. HostDataR.9.HostReadData

<table>
<tr><td><b>HW address:</b></td><td><code>0x84</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>HostDataR_9_HostReadData</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>HostDataR.9.HostReadData</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32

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
    <td colspan="8" align="center">HostReadData[31:24]</td>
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
    <td colspan="8" align="center">HostReadData[23:16]</td>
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
    <td colspan="8" align="center">HostReadData[15:8]</td>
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
    <td colspan="8" align="center">HostReadData[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | HostReadData | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |

### 2.25. HostDataR.10.HostReadData

<table>
<tr><td><b>HW address:</b></td><td><code>0x88</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>HostDataR_10_HostReadData</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>HostDataR.10.HostReadData</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32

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
    <td colspan="8" align="center">HostReadData[31:24]</td>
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
    <td colspan="8" align="center">HostReadData[23:16]</td>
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
    <td colspan="8" align="center">HostReadData[15:8]</td>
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
    <td colspan="8" align="center">HostReadData[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | HostReadData | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |

### 2.26. HostDataR.11.HostReadData

<table>
<tr><td><b>HW address:</b></td><td><code>0x8c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>HostDataR_11_HostReadData</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>HostDataR.11.HostReadData</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32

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
    <td colspan="8" align="center">HostReadData[31:24]</td>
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
    <td colspan="8" align="center">HostReadData[23:16]</td>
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
    <td colspan="8" align="center">HostReadData[15:8]</td>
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
    <td colspan="8" align="center">HostReadData[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | HostReadData | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |

### 2.27. HostDataR.12.HostReadData

<table>
<tr><td><b>HW address:</b></td><td><code>0x90</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>HostDataR_12_HostReadData</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>HostDataR.12.HostReadData</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32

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
    <td colspan="8" align="center">HostReadData[31:24]</td>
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
    <td colspan="8" align="center">HostReadData[23:16]</td>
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
    <td colspan="8" align="center">HostReadData[15:8]</td>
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
    <td colspan="8" align="center">HostReadData[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | HostReadData | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |

### 2.28. HostDataR.13.HostReadData

<table>
<tr><td><b>HW address:</b></td><td><code>0x94</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>HostDataR_13_HostReadData</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>HostDataR.13.HostReadData</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32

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
    <td colspan="8" align="center">HostReadData[31:24]</td>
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
    <td colspan="8" align="center">HostReadData[23:16]</td>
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
    <td colspan="8" align="center">HostReadData[15:8]</td>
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
    <td colspan="8" align="center">HostReadData[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | HostReadData | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |

### 2.29. HostDataR.14.HostReadData

<table>
<tr><td><b>HW address:</b></td><td><code>0x98</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>HostDataR_14_HostReadData</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>HostDataR.14.HostReadData</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32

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
    <td colspan="8" align="center">HostReadData[31:24]</td>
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
    <td colspan="8" align="center">HostReadData[23:16]</td>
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
    <td colspan="8" align="center">HostReadData[15:8]</td>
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
    <td colspan="8" align="center">HostReadData[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | HostReadData | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |

### 2.30. HostDataR.15.HostReadData

<table>
<tr><td><b>HW address:</b></td><td><code>0x9c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>HostDataR_15_HostReadData</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>HostDataR.15.HostReadData</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32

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
    <td colspan="8" align="center">HostReadData[31:24]</td>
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
    <td colspan="8" align="center">HostReadData[23:16]</td>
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
    <td colspan="8" align="center">HostReadData[15:8]</td>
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
    <td colspan="8" align="center">HostReadData[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | HostReadData | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |

### 2.31. HostDataW.0.HostWriteData

<table>
<tr><td><b>HW address:</b></td><td><code>0xa0</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>HostDataW_0_HostWriteData</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>HostDataW.0.HostWriteData</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32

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
    <td colspan="8" align="center">HostWriteData[31:24]</td>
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
    <td colspan="8" align="center">HostWriteData[23:16]</td>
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
    <td colspan="8" align="center">HostWriteData[15:8]</td>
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
    <td colspan="8" align="center">HostWriteData[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | HostWriteData | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |

### 2.32. HostDataW.1.HostWriteData

<table>
<tr><td><b>HW address:</b></td><td><code>0xa4</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>HostDataW_1_HostWriteData</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>HostDataW.1.HostWriteData</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32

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
    <td colspan="8" align="center">HostWriteData[31:24]</td>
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
    <td colspan="8" align="center">HostWriteData[23:16]</td>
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
    <td colspan="8" align="center">HostWriteData[15:8]</td>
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
    <td colspan="8" align="center">HostWriteData[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | HostWriteData | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |

### 2.33. HostDataW.2.HostWriteData

<table>
<tr><td><b>HW address:</b></td><td><code>0xa8</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>HostDataW_2_HostWriteData</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>HostDataW.2.HostWriteData</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32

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
    <td colspan="8" align="center">HostWriteData[31:24]</td>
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
    <td colspan="8" align="center">HostWriteData[23:16]</td>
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
    <td colspan="8" align="center">HostWriteData[15:8]</td>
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
    <td colspan="8" align="center">HostWriteData[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | HostWriteData | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |

### 2.34. HostDataW.3.HostWriteData

<table>
<tr><td><b>HW address:</b></td><td><code>0xac</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>HostDataW_3_HostWriteData</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>HostDataW.3.HostWriteData</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32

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
    <td colspan="8" align="center">HostWriteData[31:24]</td>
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
    <td colspan="8" align="center">HostWriteData[23:16]</td>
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
    <td colspan="8" align="center">HostWriteData[15:8]</td>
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
    <td colspan="8" align="center">HostWriteData[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | HostWriteData | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |

### 2.35. HostDataW.4.HostWriteData

<table>
<tr><td><b>HW address:</b></td><td><code>0xb0</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>HostDataW_4_HostWriteData</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>HostDataW.4.HostWriteData</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32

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
    <td colspan="8" align="center">HostWriteData[31:24]</td>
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
    <td colspan="8" align="center">HostWriteData[23:16]</td>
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
    <td colspan="8" align="center">HostWriteData[15:8]</td>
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
    <td colspan="8" align="center">HostWriteData[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | HostWriteData | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |

### 2.36. HostDataW.5.HostWriteData

<table>
<tr><td><b>HW address:</b></td><td><code>0xb4</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>HostDataW_5_HostWriteData</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>HostDataW.5.HostWriteData</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32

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
    <td colspan="8" align="center">HostWriteData[31:24]</td>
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
    <td colspan="8" align="center">HostWriteData[23:16]</td>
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
    <td colspan="8" align="center">HostWriteData[15:8]</td>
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
    <td colspan="8" align="center">HostWriteData[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | HostWriteData | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |

### 2.37. HostDataW.6.HostWriteData

<table>
<tr><td><b>HW address:</b></td><td><code>0xb8</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>HostDataW_6_HostWriteData</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>HostDataW.6.HostWriteData</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32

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
    <td colspan="8" align="center">HostWriteData[31:24]</td>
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
    <td colspan="8" align="center">HostWriteData[23:16]</td>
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
    <td colspan="8" align="center">HostWriteData[15:8]</td>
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
    <td colspan="8" align="center">HostWriteData[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | HostWriteData | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |

### 2.38. HostDataW.7.HostWriteData

<table>
<tr><td><b>HW address:</b></td><td><code>0xbc</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>HostDataW_7_HostWriteData</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>HostDataW.7.HostWriteData</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32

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
    <td colspan="8" align="center">HostWriteData[31:24]</td>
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
    <td colspan="8" align="center">HostWriteData[23:16]</td>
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
    <td colspan="8" align="center">HostWriteData[15:8]</td>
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
    <td colspan="8" align="center">HostWriteData[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | HostWriteData | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |

### 2.39. HostDataW.8.HostWriteData

<table>
<tr><td><b>HW address:</b></td><td><code>0xc0</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>HostDataW_8_HostWriteData</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>HostDataW.8.HostWriteData</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32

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
    <td colspan="8" align="center">HostWriteData[31:24]</td>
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
    <td colspan="8" align="center">HostWriteData[23:16]</td>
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
    <td colspan="8" align="center">HostWriteData[15:8]</td>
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
    <td colspan="8" align="center">HostWriteData[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | HostWriteData | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |

### 2.40. HostDataW.9.HostWriteData

<table>
<tr><td><b>HW address:</b></td><td><code>0xc4</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>HostDataW_9_HostWriteData</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>HostDataW.9.HostWriteData</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32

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
    <td colspan="8" align="center">HostWriteData[31:24]</td>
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
    <td colspan="8" align="center">HostWriteData[23:16]</td>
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
    <td colspan="8" align="center">HostWriteData[15:8]</td>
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
    <td colspan="8" align="center">HostWriteData[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | HostWriteData | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |

### 2.41. HostDataW.10.HostWriteData

<table>
<tr><td><b>HW address:</b></td><td><code>0xc8</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>HostDataW_10_HostWriteData</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>HostDataW.10.HostWriteData</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32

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
    <td colspan="8" align="center">HostWriteData[31:24]</td>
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
    <td colspan="8" align="center">HostWriteData[23:16]</td>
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
    <td colspan="8" align="center">HostWriteData[15:8]</td>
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
    <td colspan="8" align="center">HostWriteData[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | HostWriteData | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |

### 2.42. HostDataW.11.HostWriteData

<table>
<tr><td><b>HW address:</b></td><td><code>0xcc</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>HostDataW_11_HostWriteData</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>HostDataW.11.HostWriteData</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32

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
    <td colspan="8" align="center">HostWriteData[31:24]</td>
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
    <td colspan="8" align="center">HostWriteData[23:16]</td>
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
    <td colspan="8" align="center">HostWriteData[15:8]</td>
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
    <td colspan="8" align="center">HostWriteData[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | HostWriteData | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |

### 2.43. HostDataW.12.HostWriteData

<table>
<tr><td><b>HW address:</b></td><td><code>0xd0</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>HostDataW_12_HostWriteData</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>HostDataW.12.HostWriteData</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32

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
    <td colspan="8" align="center">HostWriteData[31:24]</td>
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
    <td colspan="8" align="center">HostWriteData[23:16]</td>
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
    <td colspan="8" align="center">HostWriteData[15:8]</td>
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
    <td colspan="8" align="center">HostWriteData[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | HostWriteData | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |

### 2.44. HostDataW.13.HostWriteData

<table>
<tr><td><b>HW address:</b></td><td><code>0xd4</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>HostDataW_13_HostWriteData</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>HostDataW.13.HostWriteData</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32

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
    <td colspan="8" align="center">HostWriteData[31:24]</td>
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
    <td colspan="8" align="center">HostWriteData[23:16]</td>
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
    <td colspan="8" align="center">HostWriteData[15:8]</td>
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
    <td colspan="8" align="center">HostWriteData[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | HostWriteData | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |

### 2.45. HostDataW.14.HostWriteData

<table>
<tr><td><b>HW address:</b></td><td><code>0xd8</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>HostDataW_14_HostWriteData</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>HostDataW.14.HostWriteData</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32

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
    <td colspan="8" align="center">HostWriteData[31:24]</td>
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
    <td colspan="8" align="center">HostWriteData[23:16]</td>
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
    <td colspan="8" align="center">HostWriteData[15:8]</td>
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
    <td colspan="8" align="center">HostWriteData[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | HostWriteData | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |

### 2.46. HostDataW.15.HostWriteData

<table>
<tr><td><b>HW address:</b></td><td><code>0xdc</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>HostDataW_15_HostWriteData</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>HostDataW.15.HostWriteData</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32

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
    <td colspan="8" align="center">HostWriteData[31:24]</td>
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
    <td colspan="8" align="center">HostWriteData[23:16]</td>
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
    <td colspan="8" align="center">HostWriteData[15:8]</td>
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
    <td colspan="8" align="center">HostWriteData[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | HostWriteData | DataBus for indirect Memory access Data corresponds to bits N*32+31 downto N*32 |

### 2.47. HostCtrl0

<table>
<tr><td><b>HW address:</b></td><td><code>0xe0</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0xe0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>HostCtrl0</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>HostCtrl0</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Executes a transaction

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
    <td colspan="8" align="center">addressL[31:24]</td>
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
    <td colspan="8" align="center">addressL[23:16]</td>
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
    <td colspan="8" align="center">addressL[15:8]</td>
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
    <td colspan="8" align="center">addressL[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | addressL | Low Address Bits in FPGA ram |

### 2.48. HostCtrl1

<table>
<tr><td><b>HW address:</b></td><td><code>0xe4</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0xe4</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>HostCtrl1</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>HostCtrl1</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Executes a transaction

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
    <td>RW_Flag</td>
    <td>Busy_Flag</td>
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
    <td>RamSelect</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>SetAddress</td>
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
    <td colspan="8" align="center">addressH[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 7:0 | addressH | Address (bits 39 downto 32) in FPGA ram |
| 8 | SetAddress | When '1', the address will be set by Register AddressL/AddressH, when '0' will auto increment from last used address by 64 bytes |
| 15 | RamSelect | Ram To Control '0' = I, '1'='Q' |
| 31 | RW_Flag | Execute a Read ('0') or Write ('1') |
| 30 | Busy_Flag | Busy Flag '0'=Idle '1'=Busy |

### 2.49. MuxCtrl

<table>
<tr><td><b>HW address:</b></td><td><code>0xe8</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0xe8</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>MuxCtrl</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>MuxCtrl</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Executes a transaction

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
    <td colspan="2" align="center">AXIEnable[1:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 1:0 | AXIEnable | Controls which bus to enable "00" => No bus  "01" => JESD bus "10" => SUBG Bus |

### 2.50. dc_errors

<table>
<tr><td><b>HW address:</b></td><td><code>0xec</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0xec</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>dc_errors</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>dc_errors</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Error Flags and status monitors for the data collector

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
    <td>of_data_fifo_ovfQ</td>
    <td>of_data_fifo_ufQ</td>
    <td>of_data_fifo_ovfI</td>
    <td>of_data_fifo_ufI</td>
    <td>of_out_fifo_ovfQ</td>
    <td>of_out_fifo_ovfI</td>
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
    <td>wa_data_fifo_ovfQ</td>
    <td>wa_data_fifo_ovfI</td>
    <td>wa_out_fifo_ufQ</td>
    <td>wa_out_fifo_ufI</td>
    <td>wa_out_fifo_ovfQ</td>
    <td>wa_out_fifo_ovfI</td>
    <td>width_adapt_errQ</td>
    <td>width_adapt_errI</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | width_adapt_errI | Width Adapt Error when '1' on I channel |
| 1 | width_adapt_errQ | Width Adapt Error when '1' on Q channel |
| 2 | wa_out_fifo_ovfI | wa_out_fifo_ovf Error when '1' on I channel |
| 3 | wa_out_fifo_ovfQ | wa_out_fifo_ovf Error when '1' on Q channel |
| 4 | wa_out_fifo_ufI | wa_out_fifo_uf Error when '1' on I channel |
| 5 | wa_out_fifo_ufQ | wa_out_fifo_uf Error when '1' on Q channel |
| 6 | wa_data_fifo_ovfI | wa_data_fifo_ovf Error when '1' on I channel |
| 7 | wa_data_fifo_ovfQ | wa_data_fifo_ovf Error when '1' on Q channel |
| 8 | of_out_fifo_ovfI | of_out_fifo_ovfI Error when '1' on I channel |
| 9 | of_out_fifo_ovfQ | of_out_fifo_ovfQ Error when '1' on Q channel |
| 10 | of_data_fifo_ufI | of_data_fifo_uf Error when '1' on I channel |
| 11 | of_data_fifo_ovfI | of_data_fifo_ovf Error when '1' on I Channel |
| 12 | of_data_fifo_ufQ | of_data_fifo_uf Error when '1' on Q channel |
| 13 | of_data_fifo_ovfQ | of_data_fifo_ovf Error when '1' on Q Channel |

