# aximm_reset

## 1. Memory map summary

| HW address | Type | Name | Description |
| --- | --- | --- | --- |
| `0x0` | REG | [ResetControl](#21-resetcontrol) | Controls Reset for a Reset Domain.  Each bit indicates a different staged reset domain |
| `0x4` | REG | [ResetStatus](#22-resetstatus) | Indicates the current Status of Reset |

## 2. Register description

### 2.1. ResetControl

<table>
<tr><td><b>HW address:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>ResetControl</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>ResetControl</code></td></tr>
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

### 2.2. ResetStatus

<table>
<tr><td><b>HW address:</b></td><td><code>0x4</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x4</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>ResetStatus</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>ResetStatus</code></td></tr>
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

