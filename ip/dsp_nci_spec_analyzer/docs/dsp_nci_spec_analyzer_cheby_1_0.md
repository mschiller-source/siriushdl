# dsp_nci_spec_analyzer

## 1. Memory map summary

| HW address | Type | Name | Description |
| --- | --- | --- | --- |
| `0x00` | REG | [nci_mode](#21-nci_mode) | Mode for NCI block |
| `0x04` | REG | [fft_frames_per_output](#22-fft_frames_per_output) | Indicates the number of frames to add/max/min over for each output |
| `0x08` | REG | [offset](#23-offset) | Offset to add to dB data U24.8 format |
| `0x0c-0x1b` | REPEAT | engine_errors |  |
| `0x0c-0x0f` | BLOCK | engine_errors.0 |  |
| `0x0c` | REG | [engine_errors.0.engine_errorN](#24-engine_errors0engine_errorn) |  |
| `0x10-0x13` | BLOCK | engine_errors.1 |  |
| `0x10` | REG | [engine_errors.1.engine_errorN](#25-engine_errors1engine_errorn) |  |
| `0x14-0x17` | BLOCK | engine_errors.2 |  |
| `0x14` | REG | [engine_errors.2.engine_errorN](#26-engine_errors2engine_errorn) |  |
| `0x18-0x1b` | BLOCK | engine_errors.3 |  |
| `0x18` | REG | [engine_errors.3.engine_errorN](#27-engine_errors3engine_errorn) |  |
| `0x1c` | REG | [outbuffererrors](#28-outbuffererrors) | Error Register for the output buffers |
| `0x20-0x3f` | SUBMAP | nci_data_fifo | FIFO Contains the U24.8 data in dB |
| `0x20-0x27` | SUBMAP | nci_data_fifo.InputReset | Bit0 is Resets input logic |
| `0x20` | REG | [nci_data_fifo.InputReset.ResetControl](#29-nci_data_fifoinputresetresetcontrol) | Controls Reset for a Reset Domain.  Each bit indicates a different staged reset domain |
| `0x24` | REG | [nci_data_fifo.InputReset.ResetStatus](#210-nci_data_fifoinputresetresetstatus) | Indicates the current Status of Reset |
| `0x28` | REG | [nci_data_fifo.fifo_data](#211-nci_data_fifofifo_data) | Reading This register pops one data word off the fifo |
| `0x2c` | REG | [nci_data_fifo.fifo_flags](#212-nci_data_fifofifo_flags) | Contains flags from Register |
| `0x30` | REG | [nci_data_fifo.fifo_size](#213-nci_data_fifofifo_size) | Informs software of the total depth of the fifo in 32-bit words |
| `0x34` | REG | [nci_data_fifo.fifo_count](#214-nci_data_fifofifo_count) | Contains the number of 32-bit words currently available |

## 2. Register description

### 2.1. nci_mode

<table>
<tr><td><b>HW address:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>nci_mode</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>nci_mode</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Mode for NCI block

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
    <td>axis_enable</td>
    <td>aximm_enable</td>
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
    <td colspan="4" align="center">function_select[3:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 15 | axis_enable | When '1', data will be sent to AXIS output |
| 14 | aximm_enable | When '1', data will be sent to AXIS output |
| 3:0 | function_select | 0=Decimate, 1=NCI, 2=Maximum, 3=Minimum, others for future use. |

### 2.2. fft_frames_per_output

<table>
<tr><td><b>HW address:</b></td><td><code>0x4</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x4</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>fft_frames_per_output</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>fft_frames_per_output</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Indicates the number of frames to add/max/min over for each output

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
    <td colspan="8" align="center">fft_frames_per_output[31:24]</td>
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
    <td colspan="8" align="center">fft_frames_per_output[23:16]</td>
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
    <td colspan="8" align="center">fft_frames_per_output[15:8]</td>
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
    <td colspan="8" align="center">fft_frames_per_output[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | fft_frames_per_output | Indicates the number of frames to add/max/min over for each output |

### 2.3. offset

<table>
<tr><td><b>HW address:</b></td><td><code>0x8</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x8</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>offset</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>offset</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Offset to add to dB data U24.8 format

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
    <td colspan="8" align="center">offset[31:24]</td>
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
    <td colspan="8" align="center">offset[23:16]</td>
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
    <td colspan="8" align="center">offset[15:8]</td>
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
    <td colspan="8" align="center">offset[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | offset | Offset to add to dB data U24.8 format |

### 2.4. engine_errors.0.engine_errorN

<table>
<tr><td><b>HW address:</b></td><td><code>0xc</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>engine_errors_0_engine_errorN</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>engine_errors.0.engine_errorN</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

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
    <td>eng_meta_fifo_underflowNp3</td>
    <td>eng_data_fifo_underflowNp3</td>
    <td>eng_out_fifo_overflowNp3</td>
    <td>eng_data_fifo_overflowNp3</td>
    <td>eng_meta_fifo_overflowNp3</td>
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
    <td>eng_meta_fifo_underflowNp2</td>
    <td>eng_data_fifo_underflowNp2</td>
    <td>eng_out_fifo_overflowNp2</td>
    <td>eng_data_fifo_overflowNp2</td>
    <td>eng_meta_fifo_overflowNp2</td>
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
    <td>eng_meta_fifo_underflowNp1</td>
    <td>eng_data_fifo_underflowNp1</td>
    <td>eng_out_fifo_overflowNp1</td>
    <td>eng_data_fifo_overflowNp1</td>
    <td>eng_meta_fifo_overflowNp1</td>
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
    <td>eng_meta_fifo_underflowNp0</td>
    <td>eng_data_fifo_underflowNp0</td>
    <td>eng_out_fifo_overflowNp0</td>
    <td>eng_data_fifo_overflowNp0</td>
    <td>eng_meta_fifo_overflowNp0</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | eng_meta_fifo_overflowNp0 | when '1' the meta fifo has overflowed in Engine Np0 |
| 1 | eng_data_fifo_overflowNp0 | when '1' the meta fifo has overflowed in Engine Np0 |
| 2 | eng_out_fifo_overflowNp0 | when '1' the out fifo has overflowed in Engine Np0 |
| 3 | eng_data_fifo_underflowNp0 | when '1' the data fifo has underflowed in Engine Np0 |
| 4 | eng_meta_fifo_underflowNp0 | when '1' the meta fifo has underflowed in Engine Np0 |
| 8 | eng_meta_fifo_overflowNp1 | when '1' the meta fifo has overflowed in Engine Np1 |
| 9 | eng_data_fifo_overflowNp1 | when '1' the meta fifo has overflowed in Engine Np1 |
| 10 | eng_out_fifo_overflowNp1 | when '1' the out fifo has overflowed in Engine Np1 |
| 11 | eng_data_fifo_underflowNp1 | when '1' the data fifo has underflowed in Engine Np1 |
| 12 | eng_meta_fifo_underflowNp1 | when '1' the meta fifo has underflowed in Engine Np1 |
| 16 | eng_meta_fifo_overflowNp2 | when '1' the meta fifo has overflowed in Engine Np2 |
| 17 | eng_data_fifo_overflowNp2 | when '1' the meta fifo has overflowed in Engine Np2 |
| 18 | eng_out_fifo_overflowNp2 | when '1' the out fifo has overflowed in Engine Np2 |
| 19 | eng_data_fifo_underflowNp2 | when '1' the data fifo has underflowed in Engine Np2 |
| 20 | eng_meta_fifo_underflowNp2 | when '1' the meta fifo has underflowed in Engine Np2 |
| 24 | eng_meta_fifo_overflowNp3 | when '1' the meta fifo has overflowed in Engine Np3 |
| 25 | eng_data_fifo_overflowNp3 | when '1' the meta fifo has overflowed in Engine Np3 |
| 26 | eng_out_fifo_overflowNp3 | when '1' the out fifo has overflowed in Engine Np3 |
| 27 | eng_data_fifo_underflowNp3 | when '1' the data fifo has underflowed in Engine Np3 |
| 28 | eng_meta_fifo_underflowNp3 | when '1' the meta fifo has underflowed in Engine Np3 |

### 2.5. engine_errors.1.engine_errorN

<table>
<tr><td><b>HW address:</b></td><td><code>0x10</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>engine_errors_1_engine_errorN</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>engine_errors.1.engine_errorN</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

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
    <td>eng_meta_fifo_underflowNp3</td>
    <td>eng_data_fifo_underflowNp3</td>
    <td>eng_out_fifo_overflowNp3</td>
    <td>eng_data_fifo_overflowNp3</td>
    <td>eng_meta_fifo_overflowNp3</td>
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
    <td>eng_meta_fifo_underflowNp2</td>
    <td>eng_data_fifo_underflowNp2</td>
    <td>eng_out_fifo_overflowNp2</td>
    <td>eng_data_fifo_overflowNp2</td>
    <td>eng_meta_fifo_overflowNp2</td>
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
    <td>eng_meta_fifo_underflowNp1</td>
    <td>eng_data_fifo_underflowNp1</td>
    <td>eng_out_fifo_overflowNp1</td>
    <td>eng_data_fifo_overflowNp1</td>
    <td>eng_meta_fifo_overflowNp1</td>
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
    <td>eng_meta_fifo_underflowNp0</td>
    <td>eng_data_fifo_underflowNp0</td>
    <td>eng_out_fifo_overflowNp0</td>
    <td>eng_data_fifo_overflowNp0</td>
    <td>eng_meta_fifo_overflowNp0</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | eng_meta_fifo_overflowNp0 | when '1' the meta fifo has overflowed in Engine Np0 |
| 1 | eng_data_fifo_overflowNp0 | when '1' the meta fifo has overflowed in Engine Np0 |
| 2 | eng_out_fifo_overflowNp0 | when '1' the out fifo has overflowed in Engine Np0 |
| 3 | eng_data_fifo_underflowNp0 | when '1' the data fifo has underflowed in Engine Np0 |
| 4 | eng_meta_fifo_underflowNp0 | when '1' the meta fifo has underflowed in Engine Np0 |
| 8 | eng_meta_fifo_overflowNp1 | when '1' the meta fifo has overflowed in Engine Np1 |
| 9 | eng_data_fifo_overflowNp1 | when '1' the meta fifo has overflowed in Engine Np1 |
| 10 | eng_out_fifo_overflowNp1 | when '1' the out fifo has overflowed in Engine Np1 |
| 11 | eng_data_fifo_underflowNp1 | when '1' the data fifo has underflowed in Engine Np1 |
| 12 | eng_meta_fifo_underflowNp1 | when '1' the meta fifo has underflowed in Engine Np1 |
| 16 | eng_meta_fifo_overflowNp2 | when '1' the meta fifo has overflowed in Engine Np2 |
| 17 | eng_data_fifo_overflowNp2 | when '1' the meta fifo has overflowed in Engine Np2 |
| 18 | eng_out_fifo_overflowNp2 | when '1' the out fifo has overflowed in Engine Np2 |
| 19 | eng_data_fifo_underflowNp2 | when '1' the data fifo has underflowed in Engine Np2 |
| 20 | eng_meta_fifo_underflowNp2 | when '1' the meta fifo has underflowed in Engine Np2 |
| 24 | eng_meta_fifo_overflowNp3 | when '1' the meta fifo has overflowed in Engine Np3 |
| 25 | eng_data_fifo_overflowNp3 | when '1' the meta fifo has overflowed in Engine Np3 |
| 26 | eng_out_fifo_overflowNp3 | when '1' the out fifo has overflowed in Engine Np3 |
| 27 | eng_data_fifo_underflowNp3 | when '1' the data fifo has underflowed in Engine Np3 |
| 28 | eng_meta_fifo_underflowNp3 | when '1' the meta fifo has underflowed in Engine Np3 |

### 2.6. engine_errors.2.engine_errorN

<table>
<tr><td><b>HW address:</b></td><td><code>0x14</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>engine_errors_2_engine_errorN</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>engine_errors.2.engine_errorN</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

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
    <td>eng_meta_fifo_underflowNp3</td>
    <td>eng_data_fifo_underflowNp3</td>
    <td>eng_out_fifo_overflowNp3</td>
    <td>eng_data_fifo_overflowNp3</td>
    <td>eng_meta_fifo_overflowNp3</td>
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
    <td>eng_meta_fifo_underflowNp2</td>
    <td>eng_data_fifo_underflowNp2</td>
    <td>eng_out_fifo_overflowNp2</td>
    <td>eng_data_fifo_overflowNp2</td>
    <td>eng_meta_fifo_overflowNp2</td>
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
    <td>eng_meta_fifo_underflowNp1</td>
    <td>eng_data_fifo_underflowNp1</td>
    <td>eng_out_fifo_overflowNp1</td>
    <td>eng_data_fifo_overflowNp1</td>
    <td>eng_meta_fifo_overflowNp1</td>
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
    <td>eng_meta_fifo_underflowNp0</td>
    <td>eng_data_fifo_underflowNp0</td>
    <td>eng_out_fifo_overflowNp0</td>
    <td>eng_data_fifo_overflowNp0</td>
    <td>eng_meta_fifo_overflowNp0</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | eng_meta_fifo_overflowNp0 | when '1' the meta fifo has overflowed in Engine Np0 |
| 1 | eng_data_fifo_overflowNp0 | when '1' the meta fifo has overflowed in Engine Np0 |
| 2 | eng_out_fifo_overflowNp0 | when '1' the out fifo has overflowed in Engine Np0 |
| 3 | eng_data_fifo_underflowNp0 | when '1' the data fifo has underflowed in Engine Np0 |
| 4 | eng_meta_fifo_underflowNp0 | when '1' the meta fifo has underflowed in Engine Np0 |
| 8 | eng_meta_fifo_overflowNp1 | when '1' the meta fifo has overflowed in Engine Np1 |
| 9 | eng_data_fifo_overflowNp1 | when '1' the meta fifo has overflowed in Engine Np1 |
| 10 | eng_out_fifo_overflowNp1 | when '1' the out fifo has overflowed in Engine Np1 |
| 11 | eng_data_fifo_underflowNp1 | when '1' the data fifo has underflowed in Engine Np1 |
| 12 | eng_meta_fifo_underflowNp1 | when '1' the meta fifo has underflowed in Engine Np1 |
| 16 | eng_meta_fifo_overflowNp2 | when '1' the meta fifo has overflowed in Engine Np2 |
| 17 | eng_data_fifo_overflowNp2 | when '1' the meta fifo has overflowed in Engine Np2 |
| 18 | eng_out_fifo_overflowNp2 | when '1' the out fifo has overflowed in Engine Np2 |
| 19 | eng_data_fifo_underflowNp2 | when '1' the data fifo has underflowed in Engine Np2 |
| 20 | eng_meta_fifo_underflowNp2 | when '1' the meta fifo has underflowed in Engine Np2 |
| 24 | eng_meta_fifo_overflowNp3 | when '1' the meta fifo has overflowed in Engine Np3 |
| 25 | eng_data_fifo_overflowNp3 | when '1' the meta fifo has overflowed in Engine Np3 |
| 26 | eng_out_fifo_overflowNp3 | when '1' the out fifo has overflowed in Engine Np3 |
| 27 | eng_data_fifo_underflowNp3 | when '1' the data fifo has underflowed in Engine Np3 |
| 28 | eng_meta_fifo_underflowNp3 | when '1' the meta fifo has underflowed in Engine Np3 |

### 2.7. engine_errors.3.engine_errorN

<table>
<tr><td><b>HW address:</b></td><td><code>0x18</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>engine_errors_3_engine_errorN</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>engine_errors.3.engine_errorN</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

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
    <td>eng_meta_fifo_underflowNp3</td>
    <td>eng_data_fifo_underflowNp3</td>
    <td>eng_out_fifo_overflowNp3</td>
    <td>eng_data_fifo_overflowNp3</td>
    <td>eng_meta_fifo_overflowNp3</td>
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
    <td>eng_meta_fifo_underflowNp2</td>
    <td>eng_data_fifo_underflowNp2</td>
    <td>eng_out_fifo_overflowNp2</td>
    <td>eng_data_fifo_overflowNp2</td>
    <td>eng_meta_fifo_overflowNp2</td>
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
    <td>eng_meta_fifo_underflowNp1</td>
    <td>eng_data_fifo_underflowNp1</td>
    <td>eng_out_fifo_overflowNp1</td>
    <td>eng_data_fifo_overflowNp1</td>
    <td>eng_meta_fifo_overflowNp1</td>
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
    <td>eng_meta_fifo_underflowNp0</td>
    <td>eng_data_fifo_underflowNp0</td>
    <td>eng_out_fifo_overflowNp0</td>
    <td>eng_data_fifo_overflowNp0</td>
    <td>eng_meta_fifo_overflowNp0</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | eng_meta_fifo_overflowNp0 | when '1' the meta fifo has overflowed in Engine Np0 |
| 1 | eng_data_fifo_overflowNp0 | when '1' the meta fifo has overflowed in Engine Np0 |
| 2 | eng_out_fifo_overflowNp0 | when '1' the out fifo has overflowed in Engine Np0 |
| 3 | eng_data_fifo_underflowNp0 | when '1' the data fifo has underflowed in Engine Np0 |
| 4 | eng_meta_fifo_underflowNp0 | when '1' the meta fifo has underflowed in Engine Np0 |
| 8 | eng_meta_fifo_overflowNp1 | when '1' the meta fifo has overflowed in Engine Np1 |
| 9 | eng_data_fifo_overflowNp1 | when '1' the meta fifo has overflowed in Engine Np1 |
| 10 | eng_out_fifo_overflowNp1 | when '1' the out fifo has overflowed in Engine Np1 |
| 11 | eng_data_fifo_underflowNp1 | when '1' the data fifo has underflowed in Engine Np1 |
| 12 | eng_meta_fifo_underflowNp1 | when '1' the meta fifo has underflowed in Engine Np1 |
| 16 | eng_meta_fifo_overflowNp2 | when '1' the meta fifo has overflowed in Engine Np2 |
| 17 | eng_data_fifo_overflowNp2 | when '1' the meta fifo has overflowed in Engine Np2 |
| 18 | eng_out_fifo_overflowNp2 | when '1' the out fifo has overflowed in Engine Np2 |
| 19 | eng_data_fifo_underflowNp2 | when '1' the data fifo has underflowed in Engine Np2 |
| 20 | eng_meta_fifo_underflowNp2 | when '1' the meta fifo has underflowed in Engine Np2 |
| 24 | eng_meta_fifo_overflowNp3 | when '1' the meta fifo has overflowed in Engine Np3 |
| 25 | eng_data_fifo_overflowNp3 | when '1' the meta fifo has overflowed in Engine Np3 |
| 26 | eng_out_fifo_overflowNp3 | when '1' the out fifo has overflowed in Engine Np3 |
| 27 | eng_data_fifo_underflowNp3 | when '1' the data fifo has underflowed in Engine Np3 |
| 28 | eng_meta_fifo_underflowNp3 | when '1' the meta fifo has underflowed in Engine Np3 |

### 2.8. outbuffererrors

<table>
<tr><td><b>HW address:</b></td><td><code>0x1c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>outbuffererrors</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>outbuffererrors</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Error Register for the output buffers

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
    <td>out_fifo_overflow_swout</td>
    <td>data_fifo_underflow_swout</td>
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
    <td>data_fifo_overflow_swout</td>
    <td>meta_fifo_underflow_swout</td>
    <td>meta_fifo_overflow_swout</td>
    <td>out_fifo_overflow_axisout</td>
    <td>data_fifo_underflow_axisout</td>
    <td>data_fifo_overflow_axisout</td>
    <td>meta_fifo_underflow_axisout</td>
    <td>meta_fifo_overflow_axisout</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | meta_fifo_overflow_axisout | when '1' the meta fifo has overflown |
| 1 | meta_fifo_underflow_axisout | when '1' the meta fifo has underflown |
| 2 | data_fifo_overflow_axisout | when '1' the data fifo has overflown |
| 3 | data_fifo_underflow_axisout | when '1' the data fifo has underflown |
| 4 | out_fifo_overflow_axisout | when '1' the out fifo has overflown |
| 5 | meta_fifo_overflow_swout | when '1' the meta fifo has overflown |
| 6 | meta_fifo_underflow_swout | when '1' the meta fifo has underflown |
| 7 | data_fifo_overflow_swout | when '1' the data fifo has overflown |
| 8 | data_fifo_underflow_swout | when '1' the data fifo  has underflown |
| 9 | out_fifo_overflow_swout | when '1' the out fifo  has overflown |

### 2.9. nci_data_fifo.InputReset.ResetControl

<table>
<tr><td><b>HW address:</b></td><td><code>0x20</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>nci_data_fifo_InputReset_ResetControl</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>nci_data_fifo.InputReset.ResetControl</code></td></tr>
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

### 2.10. nci_data_fifo.InputReset.ResetStatus

<table>
<tr><td><b>HW address:</b></td><td><code>0x24</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x4</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>nci_data_fifo_InputReset_ResetStatus</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>nci_data_fifo.InputReset.ResetStatus</code></td></tr>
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

### 2.11. nci_data_fifo.fifo_data

<table>
<tr><td><b>HW address:</b></td><td><code>0x28</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x8</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>nci_data_fifo_fifo_data</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>nci_data_fifo.fifo_data</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Reading This register pops one data word off the fifo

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
    <td colspan="8" align="center">fifo_data[31:24]</td>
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
    <td colspan="8" align="center">fifo_data[23:16]</td>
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
    <td colspan="8" align="center">fifo_data[15:8]</td>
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
    <td colspan="8" align="center">fifo_data[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | fifo_data | Reading This register pops one data word off the fifo |

### 2.12. nci_data_fifo.fifo_flags

<table>
<tr><td><b>HW address:</b></td><td><code>0x2c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0xc</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>nci_data_fifo_fifo_flags</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>nci_data_fifo.fifo_flags</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Contains flags from Register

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
    <td>fifo_reset</td>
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
    <td>fifo_underflow</td>
    <td>fifo_overflow</td>
    <td>fifo_empty</td>
    <td>fifo_full</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | fifo_full | When '1', indicates Fifo Is Full |
| 1 | fifo_empty | When '1', indicates Fifo Is Empty |
| 2 | fifo_overflow | When '1', indicates FIFO has overflown, must be reset to restore normal operation |
| 3 | fifo_underflow | When '1', indicates FIFO has underflown, must be reset to restore normal operation |
| 31 | fifo_reset | When Written as a '1', will reset the fifo. |

### 2.13. nci_data_fifo.fifo_size

<table>
<tr><td><b>HW address:</b></td><td><code>0x30</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x10</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>nci_data_fifo_fifo_size</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>nci_data_fifo.fifo_size</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Informs software of the total depth of the fifo in 32-bit words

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
    <td colspan="8" align="center">fifo_size[31:24]</td>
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
    <td colspan="8" align="center">fifo_size[23:16]</td>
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
    <td colspan="8" align="center">fifo_size[15:8]</td>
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
    <td colspan="8" align="center">fifo_size[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | fifo_size | Informs software of the total depth of the fifo in 32-bit words |

### 2.14. nci_data_fifo.fifo_count

<table>
<tr><td><b>HW address:</b></td><td><code>0x34</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x14</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>nci_data_fifo_fifo_count</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>nci_data_fifo.fifo_count</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Contains the number of 32-bit words currently available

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
    <td colspan="8" align="center">fifo_count[31:24]</td>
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
    <td colspan="8" align="center">fifo_count[23:16]</td>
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
    <td colspan="8" align="center">fifo_count[15:8]</td>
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
    <td colspan="8" align="center">fifo_count[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | fifo_count | Contains the number of 32-bit words currently available |

