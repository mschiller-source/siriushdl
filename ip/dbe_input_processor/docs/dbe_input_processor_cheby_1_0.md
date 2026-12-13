# dbe_input_processor

## 1. Memory map summary

| HW address | Type | Name | Description |
| --- | --- | --- | --- |
| `0x000-0x007` | SUBMAP | DBEInputResetGen | Bit0 is Jesd204 Reset, Bit1 is DSP Clock Domain, Bit2 is JESDPLL Reset, Bit3 is JESD Reset |
| `0x000` | REG | [DBEInputResetGen.ResetControl](#21-dbeinputresetgenresetcontrol) | Controls Reset for a Reset Domain.  Each bit indicates a different staged reset domain |
| `0x004` | REG | [DBEInputResetGen.ResetStatus](#22-dbeinputresetgenresetstatus) | Indicates the current Status of Reset |
| `0x008` | REG | [JESDStatus](#23-jesdstatus) | Status Registers from JESDCore |
| `0x00c-0x047` | REPEAT | iq_message_resizer |  |
| `0x00c-0x017` | BLOCK | iq_message_resizer.0 |  |
| `0x00c` | REG | [iq_message_resizer.0.MessageSize](#24-iq_message_resizer0messagesize) | Defines the number of samples in an output message, should be a multiple of 16 |
| `0x010` | REG | [iq_message_resizer.0.InputMapping](#25-iq_message_resizer0inputmapping) | 0 use input0 as real, 1 complex In0=I,In1=Q,2 In1=real, 3 swapped complex In1=I,In0=Q |
| `0x014` | REG | [iq_message_resizer.0.ResizeErrors](#26-iq_message_resizer0resizeerrors) | Error Flags for the Resize Block |
| `0x018-0x023` | BLOCK | iq_message_resizer.1 |  |
| `0x018` | REG | [iq_message_resizer.1.MessageSize](#27-iq_message_resizer1messagesize) | Defines the number of samples in an output message, should be a multiple of 16 |
| `0x01c` | REG | [iq_message_resizer.1.InputMapping](#28-iq_message_resizer1inputmapping) | 0 use input0 as real, 1 complex In0=I,In1=Q,2 In1=real, 3 swapped complex In1=I,In0=Q |
| `0x020` | REG | [iq_message_resizer.1.ResizeErrors](#29-iq_message_resizer1resizeerrors) | Error Flags for the Resize Block |
| `0x024-0x02f` | BLOCK | iq_message_resizer.2 |  |
| `0x024` | REG | [iq_message_resizer.2.MessageSize](#210-iq_message_resizer2messagesize) | Defines the number of samples in an output message, should be a multiple of 16 |
| `0x028` | REG | [iq_message_resizer.2.InputMapping](#211-iq_message_resizer2inputmapping) | 0 use input0 as real, 1 complex In0=I,In1=Q,2 In1=real, 3 swapped complex In1=I,In0=Q |
| `0x02c` | REG | [iq_message_resizer.2.ResizeErrors](#212-iq_message_resizer2resizeerrors) | Error Flags for the Resize Block |
| `0x030-0x03b` | BLOCK | iq_message_resizer.3 |  |
| `0x030` | REG | [iq_message_resizer.3.MessageSize](#213-iq_message_resizer3messagesize) | Defines the number of samples in an output message, should be a multiple of 16 |
| `0x034` | REG | [iq_message_resizer.3.InputMapping](#214-iq_message_resizer3inputmapping) | 0 use input0 as real, 1 complex In0=I,In1=Q,2 In1=real, 3 swapped complex In1=I,In0=Q |
| `0x038` | REG | [iq_message_resizer.3.ResizeErrors](#215-iq_message_resizer3resizeerrors) | Error Flags for the Resize Block |
| `0x03c-0x047` | BLOCK | iq_message_resizer.4 |  |
| `0x03c` | REG | [iq_message_resizer.4.MessageSize](#216-iq_message_resizer4messagesize) | Defines the number of samples in an output message, should be a multiple of 16 |
| `0x040` | REG | [iq_message_resizer.4.InputMapping](#217-iq_message_resizer4inputmapping) | 0 use input0 as real, 1 complex In0=I,In1=Q,2 In1=real, 3 swapped complex In1=I,In0=Q |
| `0x044` | REG | [iq_message_resizer.4.ResizeErrors](#218-iq_message_resizer4resizeerrors) | Error Flags for the Resize Block |
| `0x080-0x57f` | REPEAT | jesd_input_channels |  |
| `0x080-0x0ff` | BLOCK | jesd_input_channels.0 |  |
| `0x080` | REG | [jesd_input_channels.0.MuxControl](#219-jesd_input_channels0muxcontrol) | Selects which electronically programmable input channel to use, from up to 16. |
| `0x0c0-0x0ff` | SUBMAP | jesd_input_channels.0.jesd_input_processor | Jesd Input Processor for each input ADC |
| `0x0c0` | REG | [jesd_input_channels.0.jesd_input_processor.length_of_second](#220-jesd_input_channels0jesd_input_processorlength_of_second) | Length of A Second for this channel |
| `0x0c4` | REG | [jesd_input_channels.0.jesd_input_processor.second_delay_time](#221-jesd_input_channels0jesd_input_processorsecond_delay_time) | Amount to delay a 1pps to align properly with frame structure |
| `0x0c8` | REG | [jesd_input_channels.0.jesd_input_processor.stream_number](#222-jesd_input_channels0jesd_input_processorstream_number) | The VITA49 Stream Number for this channel |
| `0x0cc` | REG | [jesd_input_channels.0.jesd_input_processor.epoch_sec](#223-jesd_input_channels0jesd_input_processorepoch_sec) | The VITA49 Second reference set to +1 from the current time, and then use start channel Reg to "Set the time". |
| `0x0d0` | REG | [jesd_input_channels.0.jesd_input_processor.sync_sample_count](#224-jesd_input_channels0jesd_input_processorsync_sample_count) | Initial Sample Count value on initial synchronization. |
| `0x0d8` | REG | [jesd_input_channels.0.jesd_input_processor.startchannel_reg](#225-jesd_input_channels0jesd_input_processorstartchannel_reg) | Fields necessary to start or end a channel and control sync |
| `0x0dc` | REG | [jesd_input_channels.0.jesd_input_processor.pps_error](#226-jesd_input_channels0jesd_input_processorpps_error) | Captured typically 1pps to indicate the error on the 1pps signal |
| `0x0e0` | REG | [jesd_input_channels.0.jesd_input_processor.frame_error_cnt](#227-jesd_input_channels0jesd_input_processorframe_error_cnt) | Indicates the number of Frame Errors that have occured |
| `0x0e4` | REG | [jesd_input_channels.0.jesd_input_processor.multi_frames_counter](#228-jesd_input_channels0jesd_input_processormulti_frames_counter) | Indicates the number of multiframes processed |
| `0x0e8` | REG | [jesd_input_channels.0.jesd_input_processor.j204_Errors](#229-jesd_input_channels0jesd_input_processorj204_errors) | Error Flags and status monitors |
| `0x0ec` | REG | [jesd_input_channels.0.jesd_input_processor.axi_buffer_errors](#230-jesd_input_channels0jesd_input_processoraxi_buffer_errors) | Captured typically 1pps to indicate the error on the 1pps signal |
| `0x100-0x17f` | BLOCK | jesd_input_channels.1 |  |
| `0x100` | REG | [jesd_input_channels.1.MuxControl](#231-jesd_input_channels1muxcontrol) | Selects which electronically programmable input channel to use, from up to 16. |
| `0x140-0x17f` | SUBMAP | jesd_input_channels.1.jesd_input_processor | Jesd Input Processor for each input ADC |
| `0x140` | REG | [jesd_input_channels.1.jesd_input_processor.length_of_second](#232-jesd_input_channels1jesd_input_processorlength_of_second) | Length of A Second for this channel |
| `0x144` | REG | [jesd_input_channels.1.jesd_input_processor.second_delay_time](#233-jesd_input_channels1jesd_input_processorsecond_delay_time) | Amount to delay a 1pps to align properly with frame structure |
| `0x148` | REG | [jesd_input_channels.1.jesd_input_processor.stream_number](#234-jesd_input_channels1jesd_input_processorstream_number) | The VITA49 Stream Number for this channel |
| `0x14c` | REG | [jesd_input_channels.1.jesd_input_processor.epoch_sec](#235-jesd_input_channels1jesd_input_processorepoch_sec) | The VITA49 Second reference set to +1 from the current time, and then use start channel Reg to "Set the time". |
| `0x150` | REG | [jesd_input_channels.1.jesd_input_processor.sync_sample_count](#236-jesd_input_channels1jesd_input_processorsync_sample_count) | Initial Sample Count value on initial synchronization. |
| `0x158` | REG | [jesd_input_channels.1.jesd_input_processor.startchannel_reg](#237-jesd_input_channels1jesd_input_processorstartchannel_reg) | Fields necessary to start or end a channel and control sync |
| `0x15c` | REG | [jesd_input_channels.1.jesd_input_processor.pps_error](#238-jesd_input_channels1jesd_input_processorpps_error) | Captured typically 1pps to indicate the error on the 1pps signal |
| `0x160` | REG | [jesd_input_channels.1.jesd_input_processor.frame_error_cnt](#239-jesd_input_channels1jesd_input_processorframe_error_cnt) | Indicates the number of Frame Errors that have occured |
| `0x164` | REG | [jesd_input_channels.1.jesd_input_processor.multi_frames_counter](#240-jesd_input_channels1jesd_input_processormulti_frames_counter) | Indicates the number of multiframes processed |
| `0x168` | REG | [jesd_input_channels.1.jesd_input_processor.j204_Errors](#241-jesd_input_channels1jesd_input_processorj204_errors) | Error Flags and status monitors |
| `0x16c` | REG | [jesd_input_channels.1.jesd_input_processor.axi_buffer_errors](#242-jesd_input_channels1jesd_input_processoraxi_buffer_errors) | Captured typically 1pps to indicate the error on the 1pps signal |
| `0x180-0x1ff` | BLOCK | jesd_input_channels.2 |  |
| `0x180` | REG | [jesd_input_channels.2.MuxControl](#243-jesd_input_channels2muxcontrol) | Selects which electronically programmable input channel to use, from up to 16. |
| `0x1c0-0x1ff` | SUBMAP | jesd_input_channels.2.jesd_input_processor | Jesd Input Processor for each input ADC |
| `0x1c0` | REG | [jesd_input_channels.2.jesd_input_processor.length_of_second](#244-jesd_input_channels2jesd_input_processorlength_of_second) | Length of A Second for this channel |
| `0x1c4` | REG | [jesd_input_channels.2.jesd_input_processor.second_delay_time](#245-jesd_input_channels2jesd_input_processorsecond_delay_time) | Amount to delay a 1pps to align properly with frame structure |
| `0x1c8` | REG | [jesd_input_channels.2.jesd_input_processor.stream_number](#246-jesd_input_channels2jesd_input_processorstream_number) | The VITA49 Stream Number for this channel |
| `0x1cc` | REG | [jesd_input_channels.2.jesd_input_processor.epoch_sec](#247-jesd_input_channels2jesd_input_processorepoch_sec) | The VITA49 Second reference set to +1 from the current time, and then use start channel Reg to "Set the time". |
| `0x1d0` | REG | [jesd_input_channels.2.jesd_input_processor.sync_sample_count](#248-jesd_input_channels2jesd_input_processorsync_sample_count) | Initial Sample Count value on initial synchronization. |
| `0x1d8` | REG | [jesd_input_channels.2.jesd_input_processor.startchannel_reg](#249-jesd_input_channels2jesd_input_processorstartchannel_reg) | Fields necessary to start or end a channel and control sync |
| `0x1dc` | REG | [jesd_input_channels.2.jesd_input_processor.pps_error](#250-jesd_input_channels2jesd_input_processorpps_error) | Captured typically 1pps to indicate the error on the 1pps signal |
| `0x1e0` | REG | [jesd_input_channels.2.jesd_input_processor.frame_error_cnt](#251-jesd_input_channels2jesd_input_processorframe_error_cnt) | Indicates the number of Frame Errors that have occured |
| `0x1e4` | REG | [jesd_input_channels.2.jesd_input_processor.multi_frames_counter](#252-jesd_input_channels2jesd_input_processormulti_frames_counter) | Indicates the number of multiframes processed |
| `0x1e8` | REG | [jesd_input_channels.2.jesd_input_processor.j204_Errors](#253-jesd_input_channels2jesd_input_processorj204_errors) | Error Flags and status monitors |
| `0x1ec` | REG | [jesd_input_channels.2.jesd_input_processor.axi_buffer_errors](#254-jesd_input_channels2jesd_input_processoraxi_buffer_errors) | Captured typically 1pps to indicate the error on the 1pps signal |
| `0x200-0x27f` | BLOCK | jesd_input_channels.3 |  |
| `0x200` | REG | [jesd_input_channels.3.MuxControl](#255-jesd_input_channels3muxcontrol) | Selects which electronically programmable input channel to use, from up to 16. |
| `0x240-0x27f` | SUBMAP | jesd_input_channels.3.jesd_input_processor | Jesd Input Processor for each input ADC |
| `0x240` | REG | [jesd_input_channels.3.jesd_input_processor.length_of_second](#256-jesd_input_channels3jesd_input_processorlength_of_second) | Length of A Second for this channel |
| `0x244` | REG | [jesd_input_channels.3.jesd_input_processor.second_delay_time](#257-jesd_input_channels3jesd_input_processorsecond_delay_time) | Amount to delay a 1pps to align properly with frame structure |
| `0x248` | REG | [jesd_input_channels.3.jesd_input_processor.stream_number](#258-jesd_input_channels3jesd_input_processorstream_number) | The VITA49 Stream Number for this channel |
| `0x24c` | REG | [jesd_input_channels.3.jesd_input_processor.epoch_sec](#259-jesd_input_channels3jesd_input_processorepoch_sec) | The VITA49 Second reference set to +1 from the current time, and then use start channel Reg to "Set the time". |
| `0x250` | REG | [jesd_input_channels.3.jesd_input_processor.sync_sample_count](#260-jesd_input_channels3jesd_input_processorsync_sample_count) | Initial Sample Count value on initial synchronization. |
| `0x258` | REG | [jesd_input_channels.3.jesd_input_processor.startchannel_reg](#261-jesd_input_channels3jesd_input_processorstartchannel_reg) | Fields necessary to start or end a channel and control sync |
| `0x25c` | REG | [jesd_input_channels.3.jesd_input_processor.pps_error](#262-jesd_input_channels3jesd_input_processorpps_error) | Captured typically 1pps to indicate the error on the 1pps signal |
| `0x260` | REG | [jesd_input_channels.3.jesd_input_processor.frame_error_cnt](#263-jesd_input_channels3jesd_input_processorframe_error_cnt) | Indicates the number of Frame Errors that have occured |
| `0x264` | REG | [jesd_input_channels.3.jesd_input_processor.multi_frames_counter](#264-jesd_input_channels3jesd_input_processormulti_frames_counter) | Indicates the number of multiframes processed |
| `0x268` | REG | [jesd_input_channels.3.jesd_input_processor.j204_Errors](#265-jesd_input_channels3jesd_input_processorj204_errors) | Error Flags and status monitors |
| `0x26c` | REG | [jesd_input_channels.3.jesd_input_processor.axi_buffer_errors](#266-jesd_input_channels3jesd_input_processoraxi_buffer_errors) | Captured typically 1pps to indicate the error on the 1pps signal |
| `0x280-0x2ff` | BLOCK | jesd_input_channels.4 |  |
| `0x280` | REG | [jesd_input_channels.4.MuxControl](#267-jesd_input_channels4muxcontrol) | Selects which electronically programmable input channel to use, from up to 16. |
| `0x2c0-0x2ff` | SUBMAP | jesd_input_channels.4.jesd_input_processor | Jesd Input Processor for each input ADC |
| `0x2c0` | REG | [jesd_input_channels.4.jesd_input_processor.length_of_second](#268-jesd_input_channels4jesd_input_processorlength_of_second) | Length of A Second for this channel |
| `0x2c4` | REG | [jesd_input_channels.4.jesd_input_processor.second_delay_time](#269-jesd_input_channels4jesd_input_processorsecond_delay_time) | Amount to delay a 1pps to align properly with frame structure |
| `0x2c8` | REG | [jesd_input_channels.4.jesd_input_processor.stream_number](#270-jesd_input_channels4jesd_input_processorstream_number) | The VITA49 Stream Number for this channel |
| `0x2cc` | REG | [jesd_input_channels.4.jesd_input_processor.epoch_sec](#271-jesd_input_channels4jesd_input_processorepoch_sec) | The VITA49 Second reference set to +1 from the current time, and then use start channel Reg to "Set the time". |
| `0x2d0` | REG | [jesd_input_channels.4.jesd_input_processor.sync_sample_count](#272-jesd_input_channels4jesd_input_processorsync_sample_count) | Initial Sample Count value on initial synchronization. |
| `0x2d8` | REG | [jesd_input_channels.4.jesd_input_processor.startchannel_reg](#273-jesd_input_channels4jesd_input_processorstartchannel_reg) | Fields necessary to start or end a channel and control sync |
| `0x2dc` | REG | [jesd_input_channels.4.jesd_input_processor.pps_error](#274-jesd_input_channels4jesd_input_processorpps_error) | Captured typically 1pps to indicate the error on the 1pps signal |
| `0x2e0` | REG | [jesd_input_channels.4.jesd_input_processor.frame_error_cnt](#275-jesd_input_channels4jesd_input_processorframe_error_cnt) | Indicates the number of Frame Errors that have occured |
| `0x2e4` | REG | [jesd_input_channels.4.jesd_input_processor.multi_frames_counter](#276-jesd_input_channels4jesd_input_processormulti_frames_counter) | Indicates the number of multiframes processed |
| `0x2e8` | REG | [jesd_input_channels.4.jesd_input_processor.j204_Errors](#277-jesd_input_channels4jesd_input_processorj204_errors) | Error Flags and status monitors |
| `0x2ec` | REG | [jesd_input_channels.4.jesd_input_processor.axi_buffer_errors](#278-jesd_input_channels4jesd_input_processoraxi_buffer_errors) | Captured typically 1pps to indicate the error on the 1pps signal |
| `0x300-0x37f` | BLOCK | jesd_input_channels.5 |  |
| `0x300` | REG | [jesd_input_channels.5.MuxControl](#279-jesd_input_channels5muxcontrol) | Selects which electronically programmable input channel to use, from up to 16. |
| `0x340-0x37f` | SUBMAP | jesd_input_channels.5.jesd_input_processor | Jesd Input Processor for each input ADC |
| `0x340` | REG | [jesd_input_channels.5.jesd_input_processor.length_of_second](#280-jesd_input_channels5jesd_input_processorlength_of_second) | Length of A Second for this channel |
| `0x344` | REG | [jesd_input_channels.5.jesd_input_processor.second_delay_time](#281-jesd_input_channels5jesd_input_processorsecond_delay_time) | Amount to delay a 1pps to align properly with frame structure |
| `0x348` | REG | [jesd_input_channels.5.jesd_input_processor.stream_number](#282-jesd_input_channels5jesd_input_processorstream_number) | The VITA49 Stream Number for this channel |
| `0x34c` | REG | [jesd_input_channels.5.jesd_input_processor.epoch_sec](#283-jesd_input_channels5jesd_input_processorepoch_sec) | The VITA49 Second reference set to +1 from the current time, and then use start channel Reg to "Set the time". |
| `0x350` | REG | [jesd_input_channels.5.jesd_input_processor.sync_sample_count](#284-jesd_input_channels5jesd_input_processorsync_sample_count) | Initial Sample Count value on initial synchronization. |
| `0x358` | REG | [jesd_input_channels.5.jesd_input_processor.startchannel_reg](#285-jesd_input_channels5jesd_input_processorstartchannel_reg) | Fields necessary to start or end a channel and control sync |
| `0x35c` | REG | [jesd_input_channels.5.jesd_input_processor.pps_error](#286-jesd_input_channels5jesd_input_processorpps_error) | Captured typically 1pps to indicate the error on the 1pps signal |
| `0x360` | REG | [jesd_input_channels.5.jesd_input_processor.frame_error_cnt](#287-jesd_input_channels5jesd_input_processorframe_error_cnt) | Indicates the number of Frame Errors that have occured |
| `0x364` | REG | [jesd_input_channels.5.jesd_input_processor.multi_frames_counter](#288-jesd_input_channels5jesd_input_processormulti_frames_counter) | Indicates the number of multiframes processed |
| `0x368` | REG | [jesd_input_channels.5.jesd_input_processor.j204_Errors](#289-jesd_input_channels5jesd_input_processorj204_errors) | Error Flags and status monitors |
| `0x36c` | REG | [jesd_input_channels.5.jesd_input_processor.axi_buffer_errors](#290-jesd_input_channels5jesd_input_processoraxi_buffer_errors) | Captured typically 1pps to indicate the error on the 1pps signal |
| `0x380-0x3ff` | BLOCK | jesd_input_channels.6 |  |
| `0x380` | REG | [jesd_input_channels.6.MuxControl](#291-jesd_input_channels6muxcontrol) | Selects which electronically programmable input channel to use, from up to 16. |
| `0x3c0-0x3ff` | SUBMAP | jesd_input_channels.6.jesd_input_processor | Jesd Input Processor for each input ADC |
| `0x3c0` | REG | [jesd_input_channels.6.jesd_input_processor.length_of_second](#292-jesd_input_channels6jesd_input_processorlength_of_second) | Length of A Second for this channel |
| `0x3c4` | REG | [jesd_input_channels.6.jesd_input_processor.second_delay_time](#293-jesd_input_channels6jesd_input_processorsecond_delay_time) | Amount to delay a 1pps to align properly with frame structure |
| `0x3c8` | REG | [jesd_input_channels.6.jesd_input_processor.stream_number](#294-jesd_input_channels6jesd_input_processorstream_number) | The VITA49 Stream Number for this channel |
| `0x3cc` | REG | [jesd_input_channels.6.jesd_input_processor.epoch_sec](#295-jesd_input_channels6jesd_input_processorepoch_sec) | The VITA49 Second reference set to +1 from the current time, and then use start channel Reg to "Set the time". |
| `0x3d0` | REG | [jesd_input_channels.6.jesd_input_processor.sync_sample_count](#296-jesd_input_channels6jesd_input_processorsync_sample_count) | Initial Sample Count value on initial synchronization. |
| `0x3d8` | REG | [jesd_input_channels.6.jesd_input_processor.startchannel_reg](#297-jesd_input_channels6jesd_input_processorstartchannel_reg) | Fields necessary to start or end a channel and control sync |
| `0x3dc` | REG | [jesd_input_channels.6.jesd_input_processor.pps_error](#298-jesd_input_channels6jesd_input_processorpps_error) | Captured typically 1pps to indicate the error on the 1pps signal |
| `0x3e0` | REG | [jesd_input_channels.6.jesd_input_processor.frame_error_cnt](#299-jesd_input_channels6jesd_input_processorframe_error_cnt) | Indicates the number of Frame Errors that have occured |
| `0x3e4` | REG | [jesd_input_channels.6.jesd_input_processor.multi_frames_counter](#2100-jesd_input_channels6jesd_input_processormulti_frames_counter) | Indicates the number of multiframes processed |
| `0x3e8` | REG | [jesd_input_channels.6.jesd_input_processor.j204_Errors](#2101-jesd_input_channels6jesd_input_processorj204_errors) | Error Flags and status monitors |
| `0x3ec` | REG | [jesd_input_channels.6.jesd_input_processor.axi_buffer_errors](#2102-jesd_input_channels6jesd_input_processoraxi_buffer_errors) | Captured typically 1pps to indicate the error on the 1pps signal |
| `0x400-0x47f` | BLOCK | jesd_input_channels.7 |  |
| `0x400` | REG | [jesd_input_channels.7.MuxControl](#2103-jesd_input_channels7muxcontrol) | Selects which electronically programmable input channel to use, from up to 16. |
| `0x440-0x47f` | SUBMAP | jesd_input_channels.7.jesd_input_processor | Jesd Input Processor for each input ADC |
| `0x440` | REG | [jesd_input_channels.7.jesd_input_processor.length_of_second](#2104-jesd_input_channels7jesd_input_processorlength_of_second) | Length of A Second for this channel |
| `0x444` | REG | [jesd_input_channels.7.jesd_input_processor.second_delay_time](#2105-jesd_input_channels7jesd_input_processorsecond_delay_time) | Amount to delay a 1pps to align properly with frame structure |
| `0x448` | REG | [jesd_input_channels.7.jesd_input_processor.stream_number](#2106-jesd_input_channels7jesd_input_processorstream_number) | The VITA49 Stream Number for this channel |
| `0x44c` | REG | [jesd_input_channels.7.jesd_input_processor.epoch_sec](#2107-jesd_input_channels7jesd_input_processorepoch_sec) | The VITA49 Second reference set to +1 from the current time, and then use start channel Reg to "Set the time". |
| `0x450` | REG | [jesd_input_channels.7.jesd_input_processor.sync_sample_count](#2108-jesd_input_channels7jesd_input_processorsync_sample_count) | Initial Sample Count value on initial synchronization. |
| `0x458` | REG | [jesd_input_channels.7.jesd_input_processor.startchannel_reg](#2109-jesd_input_channels7jesd_input_processorstartchannel_reg) | Fields necessary to start or end a channel and control sync |
| `0x45c` | REG | [jesd_input_channels.7.jesd_input_processor.pps_error](#2110-jesd_input_channels7jesd_input_processorpps_error) | Captured typically 1pps to indicate the error on the 1pps signal |
| `0x460` | REG | [jesd_input_channels.7.jesd_input_processor.frame_error_cnt](#2111-jesd_input_channels7jesd_input_processorframe_error_cnt) | Indicates the number of Frame Errors that have occured |
| `0x464` | REG | [jesd_input_channels.7.jesd_input_processor.multi_frames_counter](#2112-jesd_input_channels7jesd_input_processormulti_frames_counter) | Indicates the number of multiframes processed |
| `0x468` | REG | [jesd_input_channels.7.jesd_input_processor.j204_Errors](#2113-jesd_input_channels7jesd_input_processorj204_errors) | Error Flags and status monitors |
| `0x46c` | REG | [jesd_input_channels.7.jesd_input_processor.axi_buffer_errors](#2114-jesd_input_channels7jesd_input_processoraxi_buffer_errors) | Captured typically 1pps to indicate the error on the 1pps signal |
| `0x480-0x4ff` | BLOCK | jesd_input_channels.8 |  |
| `0x480` | REG | [jesd_input_channels.8.MuxControl](#2115-jesd_input_channels8muxcontrol) | Selects which electronically programmable input channel to use, from up to 16. |
| `0x4c0-0x4ff` | SUBMAP | jesd_input_channels.8.jesd_input_processor | Jesd Input Processor for each input ADC |
| `0x4c0` | REG | [jesd_input_channels.8.jesd_input_processor.length_of_second](#2116-jesd_input_channels8jesd_input_processorlength_of_second) | Length of A Second for this channel |
| `0x4c4` | REG | [jesd_input_channels.8.jesd_input_processor.second_delay_time](#2117-jesd_input_channels8jesd_input_processorsecond_delay_time) | Amount to delay a 1pps to align properly with frame structure |
| `0x4c8` | REG | [jesd_input_channels.8.jesd_input_processor.stream_number](#2118-jesd_input_channels8jesd_input_processorstream_number) | The VITA49 Stream Number for this channel |
| `0x4cc` | REG | [jesd_input_channels.8.jesd_input_processor.epoch_sec](#2119-jesd_input_channels8jesd_input_processorepoch_sec) | The VITA49 Second reference set to +1 from the current time, and then use start channel Reg to "Set the time". |
| `0x4d0` | REG | [jesd_input_channels.8.jesd_input_processor.sync_sample_count](#2120-jesd_input_channels8jesd_input_processorsync_sample_count) | Initial Sample Count value on initial synchronization. |
| `0x4d8` | REG | [jesd_input_channels.8.jesd_input_processor.startchannel_reg](#2121-jesd_input_channels8jesd_input_processorstartchannel_reg) | Fields necessary to start or end a channel and control sync |
| `0x4dc` | REG | [jesd_input_channels.8.jesd_input_processor.pps_error](#2122-jesd_input_channels8jesd_input_processorpps_error) | Captured typically 1pps to indicate the error on the 1pps signal |
| `0x4e0` | REG | [jesd_input_channels.8.jesd_input_processor.frame_error_cnt](#2123-jesd_input_channels8jesd_input_processorframe_error_cnt) | Indicates the number of Frame Errors that have occured |
| `0x4e4` | REG | [jesd_input_channels.8.jesd_input_processor.multi_frames_counter](#2124-jesd_input_channels8jesd_input_processormulti_frames_counter) | Indicates the number of multiframes processed |
| `0x4e8` | REG | [jesd_input_channels.8.jesd_input_processor.j204_Errors](#2125-jesd_input_channels8jesd_input_processorj204_errors) | Error Flags and status monitors |
| `0x4ec` | REG | [jesd_input_channels.8.jesd_input_processor.axi_buffer_errors](#2126-jesd_input_channels8jesd_input_processoraxi_buffer_errors) | Captured typically 1pps to indicate the error on the 1pps signal |
| `0x500-0x57f` | BLOCK | jesd_input_channels.9 |  |
| `0x500` | REG | [jesd_input_channels.9.MuxControl](#2127-jesd_input_channels9muxcontrol) | Selects which electronically programmable input channel to use, from up to 16. |
| `0x540-0x57f` | SUBMAP | jesd_input_channels.9.jesd_input_processor | Jesd Input Processor for each input ADC |
| `0x540` | REG | [jesd_input_channels.9.jesd_input_processor.length_of_second](#2128-jesd_input_channels9jesd_input_processorlength_of_second) | Length of A Second for this channel |
| `0x544` | REG | [jesd_input_channels.9.jesd_input_processor.second_delay_time](#2129-jesd_input_channels9jesd_input_processorsecond_delay_time) | Amount to delay a 1pps to align properly with frame structure |
| `0x548` | REG | [jesd_input_channels.9.jesd_input_processor.stream_number](#2130-jesd_input_channels9jesd_input_processorstream_number) | The VITA49 Stream Number for this channel |
| `0x54c` | REG | [jesd_input_channels.9.jesd_input_processor.epoch_sec](#2131-jesd_input_channels9jesd_input_processorepoch_sec) | The VITA49 Second reference set to +1 from the current time, and then use start channel Reg to "Set the time". |
| `0x550` | REG | [jesd_input_channels.9.jesd_input_processor.sync_sample_count](#2132-jesd_input_channels9jesd_input_processorsync_sample_count) | Initial Sample Count value on initial synchronization. |
| `0x558` | REG | [jesd_input_channels.9.jesd_input_processor.startchannel_reg](#2133-jesd_input_channels9jesd_input_processorstartchannel_reg) | Fields necessary to start or end a channel and control sync |
| `0x55c` | REG | [jesd_input_channels.9.jesd_input_processor.pps_error](#2134-jesd_input_channels9jesd_input_processorpps_error) | Captured typically 1pps to indicate the error on the 1pps signal |
| `0x560` | REG | [jesd_input_channels.9.jesd_input_processor.frame_error_cnt](#2135-jesd_input_channels9jesd_input_processorframe_error_cnt) | Indicates the number of Frame Errors that have occured |
| `0x564` | REG | [jesd_input_channels.9.jesd_input_processor.multi_frames_counter](#2136-jesd_input_channels9jesd_input_processormulti_frames_counter) | Indicates the number of multiframes processed |
| `0x568` | REG | [jesd_input_channels.9.jesd_input_processor.j204_Errors](#2137-jesd_input_channels9jesd_input_processorj204_errors) | Error Flags and status monitors |
| `0x56c` | REG | [jesd_input_channels.9.jesd_input_processor.axi_buffer_errors](#2138-jesd_input_channels9jesd_input_processoraxi_buffer_errors) | Captured typically 1pps to indicate the error on the 1pps signal |

## 2. Register description

### 2.1. DBEInputResetGen.ResetControl

<table>
<tr><td><b>HW address:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>DBEInputResetGen_ResetControl</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>DBEInputResetGen.ResetControl</code></td></tr>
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

### 2.2. DBEInputResetGen.ResetStatus

<table>
<tr><td><b>HW address:</b></td><td><code>0x4</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x4</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>DBEInputResetGen_ResetStatus</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>DBEInputResetGen.ResetStatus</code></td></tr>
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

### 2.3. JESDStatus

<table>
<tr><td><b>HW address:</b></td><td><code>0x8</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x8</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>JESDStatus</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>JESDStatus</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Status Registers from JESDCore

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
    <td colspan="8" align="center">JESDStatus[31:24]</td>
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
    <td colspan="8" align="center">JESDStatus[23:16]</td>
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
    <td colspan="8" align="center">JESDStatus[15:8]</td>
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
    <td colspan="8" align="center">JESDStatus[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | JESDStatus | Status Registers from JESDCore |

### 2.4. iq_message_resizer.0.MessageSize

<table>
<tr><td><b>HW address:</b></td><td><code>0xc</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>iq_message_resizer_0_MessageSize</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>iq_message_resizer.0.MessageSize</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Defines the number of samples in an output message, should be a multiple of 16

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
    <td colspan="8" align="center">MessageSize[31:24]</td>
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
    <td colspan="8" align="center">MessageSize[23:16]</td>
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
    <td colspan="8" align="center">MessageSize[15:8]</td>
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
    <td colspan="8" align="center">MessageSize[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | MessageSize | Defines the number of samples in an output message, should be a multiple of 16 |

### 2.5. iq_message_resizer.0.InputMapping

<table>
<tr><td><b>HW address:</b></td><td><code>0x10</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x4</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>iq_message_resizer_0_InputMapping</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>iq_message_resizer.0.InputMapping</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

0 use input0 as real, 1 complex In0=I,In1=Q,2 In1=real, 3 swapped complex In1=I,In0=Q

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
    <td colspan="8" align="center">InputMapping[31:24]</td>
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
    <td colspan="8" align="center">InputMapping[23:16]</td>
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
    <td colspan="8" align="center">InputMapping[15:8]</td>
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
    <td colspan="8" align="center">InputMapping[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | InputMapping | 0 use input0 as real, 1 complex In0=I,In1=Q,2 In1=real, 3 swapped complex In1=I,In0=Q |

### 2.6. iq_message_resizer.0.ResizeErrors

<table>
<tr><td><b>HW address:</b></td><td><code>0x14</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x8</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>iq_message_resizer_0_ResizeErrors</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>iq_message_resizer.0.ResizeErrors</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Error Flags for the Resize Block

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
    <td>axis_meta_fifo_uf</td>
    <td>axis_data_fifo_uf</td>
    <td>axis_out_fifo_ovf</td>
    <td>axis_data_fifo_ovf</td>
    <td>axis_meta_fifo_ovf</td>
    <td>meta_fifo_uf</td>
    <td>meta_fifo_ovf</td>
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
    <td>input1_fifo_uf</td>
    <td>input1_fifo_ovf</td>
    <td>input0_fifo_uf</td>
    <td>input0_fifo_ovf</td>
    <td>Epoch_Mismatch</td>
    <td>Sample_Count_Mismatch</td>
    <td>Samples_in_Packet_Mismatch</td>
    <td>TimeLineOverlap</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | TimeLineOverlap | Indicates a Timeline overlap occured between the two input channels. |
| 1 | Samples_in_Packet_Mismatch | Samples in packet must match between both inputs to resize, '1' if they do not match |
| 2 | Sample_Count_Mismatch | Indicates Sample counts do not match between inputs |
| 3 | Epoch_Mismatch | Indicates Epock do not match between inputs |
| 4 | input0_fifo_ovf | Indicates the Input Fifo 0 has overflown |
| 5 | input0_fifo_uf | Indicates the Input Fifo 0 has underflown |
| 6 | input1_fifo_ovf | Indicates the Input Fifo 0 has overflown |
| 7 | input1_fifo_uf | Indicates the Input Fifo 0 has underflown |
| 8 | meta_fifo_ovf | Indicates the meta FIFO has overflown |
| 9 | meta_fifo_uf | Indicates the meta FIFO has underflown |
| 10 | axis_meta_fifo_ovf | Indicates the AXIS meta FIFO has overflown |
| 11 | axis_data_fifo_ovf | Indicates the AXIS data FIFO has overflown |
| 12 | axis_out_fifo_ovf | Indicates the AXIS out FIFO has overflown |
| 13 | axis_data_fifo_uf | Indicates the AXIS data FIFO has underflown |
| 14 | axis_meta_fifo_uf | Indicates the AXIS meta FIFO has underflown |

### 2.7. iq_message_resizer.1.MessageSize

<table>
<tr><td><b>HW address:</b></td><td><code>0x18</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>iq_message_resizer_1_MessageSize</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>iq_message_resizer.1.MessageSize</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Defines the number of samples in an output message, should be a multiple of 16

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
    <td colspan="8" align="center">MessageSize[31:24]</td>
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
    <td colspan="8" align="center">MessageSize[23:16]</td>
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
    <td colspan="8" align="center">MessageSize[15:8]</td>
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
    <td colspan="8" align="center">MessageSize[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | MessageSize | Defines the number of samples in an output message, should be a multiple of 16 |

### 2.8. iq_message_resizer.1.InputMapping

<table>
<tr><td><b>HW address:</b></td><td><code>0x1c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x4</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>iq_message_resizer_1_InputMapping</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>iq_message_resizer.1.InputMapping</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

0 use input0 as real, 1 complex In0=I,In1=Q,2 In1=real, 3 swapped complex In1=I,In0=Q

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
    <td colspan="8" align="center">InputMapping[31:24]</td>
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
    <td colspan="8" align="center">InputMapping[23:16]</td>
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
    <td colspan="8" align="center">InputMapping[15:8]</td>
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
    <td colspan="8" align="center">InputMapping[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | InputMapping | 0 use input0 as real, 1 complex In0=I,In1=Q,2 In1=real, 3 swapped complex In1=I,In0=Q |

### 2.9. iq_message_resizer.1.ResizeErrors

<table>
<tr><td><b>HW address:</b></td><td><code>0x20</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x8</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>iq_message_resizer_1_ResizeErrors</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>iq_message_resizer.1.ResizeErrors</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Error Flags for the Resize Block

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
    <td>axis_meta_fifo_uf</td>
    <td>axis_data_fifo_uf</td>
    <td>axis_out_fifo_ovf</td>
    <td>axis_data_fifo_ovf</td>
    <td>axis_meta_fifo_ovf</td>
    <td>meta_fifo_uf</td>
    <td>meta_fifo_ovf</td>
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
    <td>input1_fifo_uf</td>
    <td>input1_fifo_ovf</td>
    <td>input0_fifo_uf</td>
    <td>input0_fifo_ovf</td>
    <td>Epoch_Mismatch</td>
    <td>Sample_Count_Mismatch</td>
    <td>Samples_in_Packet_Mismatch</td>
    <td>TimeLineOverlap</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | TimeLineOverlap | Indicates a Timeline overlap occured between the two input channels. |
| 1 | Samples_in_Packet_Mismatch | Samples in packet must match between both inputs to resize, '1' if they do not match |
| 2 | Sample_Count_Mismatch | Indicates Sample counts do not match between inputs |
| 3 | Epoch_Mismatch | Indicates Epock do not match between inputs |
| 4 | input0_fifo_ovf | Indicates the Input Fifo 0 has overflown |
| 5 | input0_fifo_uf | Indicates the Input Fifo 0 has underflown |
| 6 | input1_fifo_ovf | Indicates the Input Fifo 0 has overflown |
| 7 | input1_fifo_uf | Indicates the Input Fifo 0 has underflown |
| 8 | meta_fifo_ovf | Indicates the meta FIFO has overflown |
| 9 | meta_fifo_uf | Indicates the meta FIFO has underflown |
| 10 | axis_meta_fifo_ovf | Indicates the AXIS meta FIFO has overflown |
| 11 | axis_data_fifo_ovf | Indicates the AXIS data FIFO has overflown |
| 12 | axis_out_fifo_ovf | Indicates the AXIS out FIFO has overflown |
| 13 | axis_data_fifo_uf | Indicates the AXIS data FIFO has underflown |
| 14 | axis_meta_fifo_uf | Indicates the AXIS meta FIFO has underflown |

### 2.10. iq_message_resizer.2.MessageSize

<table>
<tr><td><b>HW address:</b></td><td><code>0x24</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>iq_message_resizer_2_MessageSize</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>iq_message_resizer.2.MessageSize</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Defines the number of samples in an output message, should be a multiple of 16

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
    <td colspan="8" align="center">MessageSize[31:24]</td>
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
    <td colspan="8" align="center">MessageSize[23:16]</td>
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
    <td colspan="8" align="center">MessageSize[15:8]</td>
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
    <td colspan="8" align="center">MessageSize[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | MessageSize | Defines the number of samples in an output message, should be a multiple of 16 |

### 2.11. iq_message_resizer.2.InputMapping

<table>
<tr><td><b>HW address:</b></td><td><code>0x28</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x4</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>iq_message_resizer_2_InputMapping</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>iq_message_resizer.2.InputMapping</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

0 use input0 as real, 1 complex In0=I,In1=Q,2 In1=real, 3 swapped complex In1=I,In0=Q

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
    <td colspan="8" align="center">InputMapping[31:24]</td>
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
    <td colspan="8" align="center">InputMapping[23:16]</td>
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
    <td colspan="8" align="center">InputMapping[15:8]</td>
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
    <td colspan="8" align="center">InputMapping[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | InputMapping | 0 use input0 as real, 1 complex In0=I,In1=Q,2 In1=real, 3 swapped complex In1=I,In0=Q |

### 2.12. iq_message_resizer.2.ResizeErrors

<table>
<tr><td><b>HW address:</b></td><td><code>0x2c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x8</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>iq_message_resizer_2_ResizeErrors</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>iq_message_resizer.2.ResizeErrors</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Error Flags for the Resize Block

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
    <td>axis_meta_fifo_uf</td>
    <td>axis_data_fifo_uf</td>
    <td>axis_out_fifo_ovf</td>
    <td>axis_data_fifo_ovf</td>
    <td>axis_meta_fifo_ovf</td>
    <td>meta_fifo_uf</td>
    <td>meta_fifo_ovf</td>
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
    <td>input1_fifo_uf</td>
    <td>input1_fifo_ovf</td>
    <td>input0_fifo_uf</td>
    <td>input0_fifo_ovf</td>
    <td>Epoch_Mismatch</td>
    <td>Sample_Count_Mismatch</td>
    <td>Samples_in_Packet_Mismatch</td>
    <td>TimeLineOverlap</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | TimeLineOverlap | Indicates a Timeline overlap occured between the two input channels. |
| 1 | Samples_in_Packet_Mismatch | Samples in packet must match between both inputs to resize, '1' if they do not match |
| 2 | Sample_Count_Mismatch | Indicates Sample counts do not match between inputs |
| 3 | Epoch_Mismatch | Indicates Epock do not match between inputs |
| 4 | input0_fifo_ovf | Indicates the Input Fifo 0 has overflown |
| 5 | input0_fifo_uf | Indicates the Input Fifo 0 has underflown |
| 6 | input1_fifo_ovf | Indicates the Input Fifo 0 has overflown |
| 7 | input1_fifo_uf | Indicates the Input Fifo 0 has underflown |
| 8 | meta_fifo_ovf | Indicates the meta FIFO has overflown |
| 9 | meta_fifo_uf | Indicates the meta FIFO has underflown |
| 10 | axis_meta_fifo_ovf | Indicates the AXIS meta FIFO has overflown |
| 11 | axis_data_fifo_ovf | Indicates the AXIS data FIFO has overflown |
| 12 | axis_out_fifo_ovf | Indicates the AXIS out FIFO has overflown |
| 13 | axis_data_fifo_uf | Indicates the AXIS data FIFO has underflown |
| 14 | axis_meta_fifo_uf | Indicates the AXIS meta FIFO has underflown |

### 2.13. iq_message_resizer.3.MessageSize

<table>
<tr><td><b>HW address:</b></td><td><code>0x30</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>iq_message_resizer_3_MessageSize</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>iq_message_resizer.3.MessageSize</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Defines the number of samples in an output message, should be a multiple of 16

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
    <td colspan="8" align="center">MessageSize[31:24]</td>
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
    <td colspan="8" align="center">MessageSize[23:16]</td>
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
    <td colspan="8" align="center">MessageSize[15:8]</td>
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
    <td colspan="8" align="center">MessageSize[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | MessageSize | Defines the number of samples in an output message, should be a multiple of 16 |

### 2.14. iq_message_resizer.3.InputMapping

<table>
<tr><td><b>HW address:</b></td><td><code>0x34</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x4</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>iq_message_resizer_3_InputMapping</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>iq_message_resizer.3.InputMapping</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

0 use input0 as real, 1 complex In0=I,In1=Q,2 In1=real, 3 swapped complex In1=I,In0=Q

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
    <td colspan="8" align="center">InputMapping[31:24]</td>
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
    <td colspan="8" align="center">InputMapping[23:16]</td>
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
    <td colspan="8" align="center">InputMapping[15:8]</td>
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
    <td colspan="8" align="center">InputMapping[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | InputMapping | 0 use input0 as real, 1 complex In0=I,In1=Q,2 In1=real, 3 swapped complex In1=I,In0=Q |

### 2.15. iq_message_resizer.3.ResizeErrors

<table>
<tr><td><b>HW address:</b></td><td><code>0x38</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x8</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>iq_message_resizer_3_ResizeErrors</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>iq_message_resizer.3.ResizeErrors</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Error Flags for the Resize Block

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
    <td>axis_meta_fifo_uf</td>
    <td>axis_data_fifo_uf</td>
    <td>axis_out_fifo_ovf</td>
    <td>axis_data_fifo_ovf</td>
    <td>axis_meta_fifo_ovf</td>
    <td>meta_fifo_uf</td>
    <td>meta_fifo_ovf</td>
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
    <td>input1_fifo_uf</td>
    <td>input1_fifo_ovf</td>
    <td>input0_fifo_uf</td>
    <td>input0_fifo_ovf</td>
    <td>Epoch_Mismatch</td>
    <td>Sample_Count_Mismatch</td>
    <td>Samples_in_Packet_Mismatch</td>
    <td>TimeLineOverlap</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | TimeLineOverlap | Indicates a Timeline overlap occured between the two input channels. |
| 1 | Samples_in_Packet_Mismatch | Samples in packet must match between both inputs to resize, '1' if they do not match |
| 2 | Sample_Count_Mismatch | Indicates Sample counts do not match between inputs |
| 3 | Epoch_Mismatch | Indicates Epock do not match between inputs |
| 4 | input0_fifo_ovf | Indicates the Input Fifo 0 has overflown |
| 5 | input0_fifo_uf | Indicates the Input Fifo 0 has underflown |
| 6 | input1_fifo_ovf | Indicates the Input Fifo 0 has overflown |
| 7 | input1_fifo_uf | Indicates the Input Fifo 0 has underflown |
| 8 | meta_fifo_ovf | Indicates the meta FIFO has overflown |
| 9 | meta_fifo_uf | Indicates the meta FIFO has underflown |
| 10 | axis_meta_fifo_ovf | Indicates the AXIS meta FIFO has overflown |
| 11 | axis_data_fifo_ovf | Indicates the AXIS data FIFO has overflown |
| 12 | axis_out_fifo_ovf | Indicates the AXIS out FIFO has overflown |
| 13 | axis_data_fifo_uf | Indicates the AXIS data FIFO has underflown |
| 14 | axis_meta_fifo_uf | Indicates the AXIS meta FIFO has underflown |

### 2.16. iq_message_resizer.4.MessageSize

<table>
<tr><td><b>HW address:</b></td><td><code>0x3c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>iq_message_resizer_4_MessageSize</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>iq_message_resizer.4.MessageSize</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Defines the number of samples in an output message, should be a multiple of 16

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
    <td colspan="8" align="center">MessageSize[31:24]</td>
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
    <td colspan="8" align="center">MessageSize[23:16]</td>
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
    <td colspan="8" align="center">MessageSize[15:8]</td>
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
    <td colspan="8" align="center">MessageSize[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | MessageSize | Defines the number of samples in an output message, should be a multiple of 16 |

### 2.17. iq_message_resizer.4.InputMapping

<table>
<tr><td><b>HW address:</b></td><td><code>0x40</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x4</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>iq_message_resizer_4_InputMapping</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>iq_message_resizer.4.InputMapping</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

0 use input0 as real, 1 complex In0=I,In1=Q,2 In1=real, 3 swapped complex In1=I,In0=Q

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
    <td colspan="8" align="center">InputMapping[31:24]</td>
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
    <td colspan="8" align="center">InputMapping[23:16]</td>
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
    <td colspan="8" align="center">InputMapping[15:8]</td>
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
    <td colspan="8" align="center">InputMapping[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | InputMapping | 0 use input0 as real, 1 complex In0=I,In1=Q,2 In1=real, 3 swapped complex In1=I,In0=Q |

### 2.18. iq_message_resizer.4.ResizeErrors

<table>
<tr><td><b>HW address:</b></td><td><code>0x44</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x8</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>iq_message_resizer_4_ResizeErrors</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>iq_message_resizer.4.ResizeErrors</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Error Flags for the Resize Block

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
    <td>axis_meta_fifo_uf</td>
    <td>axis_data_fifo_uf</td>
    <td>axis_out_fifo_ovf</td>
    <td>axis_data_fifo_ovf</td>
    <td>axis_meta_fifo_ovf</td>
    <td>meta_fifo_uf</td>
    <td>meta_fifo_ovf</td>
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
    <td>input1_fifo_uf</td>
    <td>input1_fifo_ovf</td>
    <td>input0_fifo_uf</td>
    <td>input0_fifo_ovf</td>
    <td>Epoch_Mismatch</td>
    <td>Sample_Count_Mismatch</td>
    <td>Samples_in_Packet_Mismatch</td>
    <td>TimeLineOverlap</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | TimeLineOverlap | Indicates a Timeline overlap occured between the two input channels. |
| 1 | Samples_in_Packet_Mismatch | Samples in packet must match between both inputs to resize, '1' if they do not match |
| 2 | Sample_Count_Mismatch | Indicates Sample counts do not match between inputs |
| 3 | Epoch_Mismatch | Indicates Epock do not match between inputs |
| 4 | input0_fifo_ovf | Indicates the Input Fifo 0 has overflown |
| 5 | input0_fifo_uf | Indicates the Input Fifo 0 has underflown |
| 6 | input1_fifo_ovf | Indicates the Input Fifo 0 has overflown |
| 7 | input1_fifo_uf | Indicates the Input Fifo 0 has underflown |
| 8 | meta_fifo_ovf | Indicates the meta FIFO has overflown |
| 9 | meta_fifo_uf | Indicates the meta FIFO has underflown |
| 10 | axis_meta_fifo_ovf | Indicates the AXIS meta FIFO has overflown |
| 11 | axis_data_fifo_ovf | Indicates the AXIS data FIFO has overflown |
| 12 | axis_out_fifo_ovf | Indicates the AXIS out FIFO has overflown |
| 13 | axis_data_fifo_uf | Indicates the AXIS data FIFO has underflown |
| 14 | axis_meta_fifo_uf | Indicates the AXIS meta FIFO has underflown |

### 2.19. jesd_input_channels.0.MuxControl

<table>
<tr><td><b>HW address:</b></td><td><code>0x80</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_0_MuxControl</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.0.MuxControl</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Selects which electronically programmable input channel to use, from up to 16.

<table>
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
    <td colspan="8" align="center">MuxControl[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 7:0 | MuxControl | Selects which electronically programmable input channel to use, from up to 16. |

### 2.20. jesd_input_channels.0.jesd_input_processor.length_of_second

<table>
<tr><td><b>HW address:</b></td><td><code>0xc0</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_0_jesd_input_processor_length_of_second</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.0.jesd_input_processor.length_of_second</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Length of A Second for this channel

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
    <td colspan="8" align="center">length_of_second[31:24]</td>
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
    <td colspan="8" align="center">length_of_second[23:16]</td>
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
    <td colspan="8" align="center">length_of_second[15:8]</td>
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
    <td colspan="8" align="center">length_of_second[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | length_of_second | Length of A Second for this channel |

### 2.21. jesd_input_channels.0.jesd_input_processor.second_delay_time

<table>
<tr><td><b>HW address:</b></td><td><code>0xc4</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x4</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_0_jesd_input_processor_second_delay_time</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.0.jesd_input_processor.second_delay_time</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Amount to delay a 1pps to align properly with frame structure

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
    <td colspan="8" align="center">second_delay_time[31:24]</td>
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
    <td colspan="8" align="center">second_delay_time[23:16]</td>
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
    <td colspan="8" align="center">second_delay_time[15:8]</td>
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
    <td colspan="8" align="center">second_delay_time[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | second_delay_time | Amount to delay a 1pps to align properly with frame structure |

### 2.22. jesd_input_channels.0.jesd_input_processor.stream_number

<table>
<tr><td><b>HW address:</b></td><td><code>0xc8</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x8</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_0_jesd_input_processor_stream_number</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.0.jesd_input_processor.stream_number</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

The VITA49 Stream Number for this channel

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
    <td colspan="8" align="center">stream_number[31:24]</td>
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
    <td colspan="8" align="center">stream_number[23:16]</td>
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
    <td colspan="8" align="center">stream_number[15:8]</td>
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
    <td colspan="8" align="center">stream_number[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | stream_number | The VITA49 Stream Number for this channel |

### 2.23. jesd_input_channels.0.jesd_input_processor.epoch_sec

<table>
<tr><td><b>HW address:</b></td><td><code>0xcc</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0xc</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_0_jesd_input_processor_epoch_sec</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.0.jesd_input_processor.epoch_sec</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

The VITA49 Second reference set to +1 from the current time, and then use start channel Reg to "Set the time".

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
    <td colspan="8" align="center">epoch_sec[31:24]</td>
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
    <td colspan="8" align="center">epoch_sec[23:16]</td>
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
    <td colspan="8" align="center">epoch_sec[15:8]</td>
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
    <td colspan="8" align="center">epoch_sec[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | epoch_sec | The VITA49 Second reference set to +1 from the current time, and then use start channel Reg to "Set the time". |

### 2.24. jesd_input_channels.0.jesd_input_processor.sync_sample_count

<table>
<tr><td><b>HW address:</b></td><td><code>0xd0</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x10</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_0_jesd_input_processor_sync_sample_count</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.0.jesd_input_processor.sync_sample_count</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Initial Sample Count value on initial synchronization.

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
    <td colspan="8" align="center">sync_sample_count[63:56]</td>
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
    <td colspan="8" align="center">sync_sample_count[55:48]</td>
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
    <td colspan="8" align="center">sync_sample_count[47:40]</td>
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
    <td colspan="8" align="center">sync_sample_count[39:32]</td>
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
    <td colspan="8" align="center">sync_sample_count[31:24]</td>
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
    <td colspan="8" align="center">sync_sample_count[23:16]</td>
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
    <td colspan="8" align="center">sync_sample_count[15:8]</td>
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
    <td colspan="8" align="center">sync_sample_count[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 63:0 | sync_sample_count | Initial Sample Count value on initial synchronization. |

### 2.25. jesd_input_channels.0.jesd_input_processor.startchannel_reg

<table>
<tr><td><b>HW address:</b></td><td><code>0xd8</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x18</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_0_jesd_input_processor_startchannel_reg</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.0.jesd_input_processor.startchannel_reg</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Fields necessary to start or end a channel and control sync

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
    <td colspan="8" align="center">delay_mux_reg[7:0]</td>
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
    <td>Enable_Input_Processor</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>pps_sync_req</td>
    <td>channel_changing_flag</td>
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
    <td colspan="8" align="center">fpga_channel_num[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 7:0 | fpga_channel_num | Channel Number to use internally on DBE |
| 8 | channel_changing_flag | set to '1' when channel is about to change, set to '0' (and set new channel number above) when channel change complete |
| 9 | pps_sync_req | Request Synchronization to 1pps to '1' when a pps sync is request, must be set at the bottom of a sec, about 1/2 sec before 1pps is expected |
| 15 | Enable_Input_Processor | Set to '1' by software to allow channels to start |
| 31:24 | delay_mux_reg | Single cycle delays to data within framing, use to realign miss-synced ADCs, should be 0 if ADCs have delay matched SYSref lines |

### 2.26. jesd_input_channels.0.jesd_input_processor.pps_error

<table>
<tr><td><b>HW address:</b></td><td><code>0xdc</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_0_jesd_input_processor_pps_error</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.0.jesd_input_processor.pps_error</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Captured typically 1pps to indicate the error on the 1pps signal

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
    <td colspan="8" align="center">pps_error[31:24]</td>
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
    <td colspan="8" align="center">pps_error[23:16]</td>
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
    <td colspan="8" align="center">pps_error[15:8]</td>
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
    <td colspan="8" align="center">pps_error[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | pps_error | Captured typically 1pps to indicate the error on the 1pps signal |

### 2.27. jesd_input_channels.0.jesd_input_processor.frame_error_cnt

<table>
<tr><td><b>HW address:</b></td><td><code>0xe0</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x20</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_0_jesd_input_processor_frame_error_cnt</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.0.jesd_input_processor.frame_error_cnt</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Indicates the number of Frame Errors that have occured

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
    <td colspan="8" align="center">frame_error_cnt[31:24]</td>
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
    <td colspan="8" align="center">frame_error_cnt[23:16]</td>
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
    <td colspan="8" align="center">frame_error_cnt[15:8]</td>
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
    <td colspan="8" align="center">frame_error_cnt[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | frame_error_cnt | Indicates the number of Frame Errors that have occured |

### 2.28. jesd_input_channels.0.jesd_input_processor.multi_frames_counter

<table>
<tr><td><b>HW address:</b></td><td><code>0xe4</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x24</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_0_jesd_input_processor_multi_frames_counter</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.0.jesd_input_processor.multi_frames_counter</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Indicates the number of multiframes processed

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
    <td colspan="8" align="center">multi_frames_counter[31:24]</td>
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
    <td colspan="8" align="center">multi_frames_counter[23:16]</td>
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
    <td colspan="8" align="center">multi_frames_counter[15:8]</td>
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
    <td colspan="8" align="center">multi_frames_counter[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | multi_frames_counter | Indicates the number of multiframes processed |

### 2.29. jesd_input_channels.0.jesd_input_processor.j204_Errors

<table>
<tr><td><b>HW address:</b></td><td><code>0xe8</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x28</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_0_jesd_input_processor_j204_Errors</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.0.jesd_input_processor.j204_Errors</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Error Flags and status monitors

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
    <td>meta_fifo_ovf</td>
    <td>channe_to_channel_frame_error</td>
    <td>frame_to_long_error</td>
    <td>pps_error_flag</td>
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
    <td colspan="8" align="center">pps_arrival_frame[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 7:0 | pps_arrival_frame | Tuning indicator for pps delay, should always be between 6-10 in normal operation |
| 16 | pps_error_flag | Indicates an Error has occured on 1pps |
| 17 | frame_to_long_error | Indicates a JESD Framining error has occurred |
| 18 | channe_to_channel_frame_error | Indicates the JESD Pre AXI FIFO Overflow has occurred |
| 19 | meta_fifo_ovf | Indicates the Packet Meta fifo has overflown |

### 2.30. jesd_input_channels.0.jesd_input_processor.axi_buffer_errors

<table>
<tr><td><b>HW address:</b></td><td><code>0xec</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x2c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_0_jesd_input_processor_axi_buffer_errors</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.0.jesd_input_processor.axi_buffer_errors</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Captured typically 1pps to indicate the error on the 1pps signal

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
    <td>width_adapt_datafifo_overflow</td>
    <td>width_adapt_datafifo_underflow</td>
    <td>width_out_fifo_ovf</td>
    <td>width_adapt_error</td>
    <td>predata_fifo_uf</td>
    <td>predata_fifo_ovf</td>
    <td>preout_fifo_ovf</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | preout_fifo_ovf | Indicates a width adaption error |
| 1 | predata_fifo_ovf | Indicates a preout fifo overflow |
| 2 | predata_fifo_uf | Indicates a pre-data fifo underflow |
| 3 | width_adapt_error | Width adapter output fifo overflow |
| 4 | width_out_fifo_ovf | Width adapter data fifo underflow |
| 5 | width_adapt_datafifo_underflow | Width adapter data fifo overflow |
| 6 | width_adapt_datafifo_overflow | AXIS output meta fifo overflow |

### 2.31. jesd_input_channels.1.MuxControl

<table>
<tr><td><b>HW address:</b></td><td><code>0x100</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_1_MuxControl</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.1.MuxControl</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Selects which electronically programmable input channel to use, from up to 16.

<table>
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
    <td colspan="8" align="center">MuxControl[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 7:0 | MuxControl | Selects which electronically programmable input channel to use, from up to 16. |

### 2.32. jesd_input_channels.1.jesd_input_processor.length_of_second

<table>
<tr><td><b>HW address:</b></td><td><code>0x140</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_1_jesd_input_processor_length_of_second</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.1.jesd_input_processor.length_of_second</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Length of A Second for this channel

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
    <td colspan="8" align="center">length_of_second[31:24]</td>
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
    <td colspan="8" align="center">length_of_second[23:16]</td>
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
    <td colspan="8" align="center">length_of_second[15:8]</td>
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
    <td colspan="8" align="center">length_of_second[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | length_of_second | Length of A Second for this channel |

### 2.33. jesd_input_channels.1.jesd_input_processor.second_delay_time

<table>
<tr><td><b>HW address:</b></td><td><code>0x144</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x4</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_1_jesd_input_processor_second_delay_time</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.1.jesd_input_processor.second_delay_time</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Amount to delay a 1pps to align properly with frame structure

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
    <td colspan="8" align="center">second_delay_time[31:24]</td>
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
    <td colspan="8" align="center">second_delay_time[23:16]</td>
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
    <td colspan="8" align="center">second_delay_time[15:8]</td>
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
    <td colspan="8" align="center">second_delay_time[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | second_delay_time | Amount to delay a 1pps to align properly with frame structure |

### 2.34. jesd_input_channels.1.jesd_input_processor.stream_number

<table>
<tr><td><b>HW address:</b></td><td><code>0x148</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x8</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_1_jesd_input_processor_stream_number</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.1.jesd_input_processor.stream_number</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

The VITA49 Stream Number for this channel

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
    <td colspan="8" align="center">stream_number[31:24]</td>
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
    <td colspan="8" align="center">stream_number[23:16]</td>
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
    <td colspan="8" align="center">stream_number[15:8]</td>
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
    <td colspan="8" align="center">stream_number[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | stream_number | The VITA49 Stream Number for this channel |

### 2.35. jesd_input_channels.1.jesd_input_processor.epoch_sec

<table>
<tr><td><b>HW address:</b></td><td><code>0x14c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0xc</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_1_jesd_input_processor_epoch_sec</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.1.jesd_input_processor.epoch_sec</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

The VITA49 Second reference set to +1 from the current time, and then use start channel Reg to "Set the time".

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
    <td colspan="8" align="center">epoch_sec[31:24]</td>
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
    <td colspan="8" align="center">epoch_sec[23:16]</td>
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
    <td colspan="8" align="center">epoch_sec[15:8]</td>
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
    <td colspan="8" align="center">epoch_sec[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | epoch_sec | The VITA49 Second reference set to +1 from the current time, and then use start channel Reg to "Set the time". |

### 2.36. jesd_input_channels.1.jesd_input_processor.sync_sample_count

<table>
<tr><td><b>HW address:</b></td><td><code>0x150</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x10</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_1_jesd_input_processor_sync_sample_count</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.1.jesd_input_processor.sync_sample_count</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Initial Sample Count value on initial synchronization.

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
    <td colspan="8" align="center">sync_sample_count[63:56]</td>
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
    <td colspan="8" align="center">sync_sample_count[55:48]</td>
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
    <td colspan="8" align="center">sync_sample_count[47:40]</td>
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
    <td colspan="8" align="center">sync_sample_count[39:32]</td>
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
    <td colspan="8" align="center">sync_sample_count[31:24]</td>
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
    <td colspan="8" align="center">sync_sample_count[23:16]</td>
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
    <td colspan="8" align="center">sync_sample_count[15:8]</td>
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
    <td colspan="8" align="center">sync_sample_count[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 63:0 | sync_sample_count | Initial Sample Count value on initial synchronization. |

### 2.37. jesd_input_channels.1.jesd_input_processor.startchannel_reg

<table>
<tr><td><b>HW address:</b></td><td><code>0x158</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x18</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_1_jesd_input_processor_startchannel_reg</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.1.jesd_input_processor.startchannel_reg</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Fields necessary to start or end a channel and control sync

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
    <td colspan="8" align="center">delay_mux_reg[7:0]</td>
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
    <td>Enable_Input_Processor</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>pps_sync_req</td>
    <td>channel_changing_flag</td>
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
    <td colspan="8" align="center">fpga_channel_num[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 7:0 | fpga_channel_num | Channel Number to use internally on DBE |
| 8 | channel_changing_flag | set to '1' when channel is about to change, set to '0' (and set new channel number above) when channel change complete |
| 9 | pps_sync_req | Request Synchronization to 1pps to '1' when a pps sync is request, must be set at the bottom of a sec, about 1/2 sec before 1pps is expected |
| 15 | Enable_Input_Processor | Set to '1' by software to allow channels to start |
| 31:24 | delay_mux_reg | Single cycle delays to data within framing, use to realign miss-synced ADCs, should be 0 if ADCs have delay matched SYSref lines |

### 2.38. jesd_input_channels.1.jesd_input_processor.pps_error

<table>
<tr><td><b>HW address:</b></td><td><code>0x15c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_1_jesd_input_processor_pps_error</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.1.jesd_input_processor.pps_error</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Captured typically 1pps to indicate the error on the 1pps signal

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
    <td colspan="8" align="center">pps_error[31:24]</td>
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
    <td colspan="8" align="center">pps_error[23:16]</td>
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
    <td colspan="8" align="center">pps_error[15:8]</td>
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
    <td colspan="8" align="center">pps_error[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | pps_error | Captured typically 1pps to indicate the error on the 1pps signal |

### 2.39. jesd_input_channels.1.jesd_input_processor.frame_error_cnt

<table>
<tr><td><b>HW address:</b></td><td><code>0x160</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x20</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_1_jesd_input_processor_frame_error_cnt</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.1.jesd_input_processor.frame_error_cnt</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Indicates the number of Frame Errors that have occured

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
    <td colspan="8" align="center">frame_error_cnt[31:24]</td>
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
    <td colspan="8" align="center">frame_error_cnt[23:16]</td>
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
    <td colspan="8" align="center">frame_error_cnt[15:8]</td>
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
    <td colspan="8" align="center">frame_error_cnt[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | frame_error_cnt | Indicates the number of Frame Errors that have occured |

### 2.40. jesd_input_channels.1.jesd_input_processor.multi_frames_counter

<table>
<tr><td><b>HW address:</b></td><td><code>0x164</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x24</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_1_jesd_input_processor_multi_frames_counter</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.1.jesd_input_processor.multi_frames_counter</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Indicates the number of multiframes processed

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
    <td colspan="8" align="center">multi_frames_counter[31:24]</td>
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
    <td colspan="8" align="center">multi_frames_counter[23:16]</td>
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
    <td colspan="8" align="center">multi_frames_counter[15:8]</td>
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
    <td colspan="8" align="center">multi_frames_counter[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | multi_frames_counter | Indicates the number of multiframes processed |

### 2.41. jesd_input_channels.1.jesd_input_processor.j204_Errors

<table>
<tr><td><b>HW address:</b></td><td><code>0x168</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x28</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_1_jesd_input_processor_j204_Errors</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.1.jesd_input_processor.j204_Errors</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Error Flags and status monitors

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
    <td>meta_fifo_ovf</td>
    <td>channe_to_channel_frame_error</td>
    <td>frame_to_long_error</td>
    <td>pps_error_flag</td>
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
    <td colspan="8" align="center">pps_arrival_frame[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 7:0 | pps_arrival_frame | Tuning indicator for pps delay, should always be between 6-10 in normal operation |
| 16 | pps_error_flag | Indicates an Error has occured on 1pps |
| 17 | frame_to_long_error | Indicates a JESD Framining error has occurred |
| 18 | channe_to_channel_frame_error | Indicates the JESD Pre AXI FIFO Overflow has occurred |
| 19 | meta_fifo_ovf | Indicates the Packet Meta fifo has overflown |

### 2.42. jesd_input_channels.1.jesd_input_processor.axi_buffer_errors

<table>
<tr><td><b>HW address:</b></td><td><code>0x16c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x2c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_1_jesd_input_processor_axi_buffer_errors</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.1.jesd_input_processor.axi_buffer_errors</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Captured typically 1pps to indicate the error on the 1pps signal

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
    <td>width_adapt_datafifo_overflow</td>
    <td>width_adapt_datafifo_underflow</td>
    <td>width_out_fifo_ovf</td>
    <td>width_adapt_error</td>
    <td>predata_fifo_uf</td>
    <td>predata_fifo_ovf</td>
    <td>preout_fifo_ovf</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | preout_fifo_ovf | Indicates a width adaption error |
| 1 | predata_fifo_ovf | Indicates a preout fifo overflow |
| 2 | predata_fifo_uf | Indicates a pre-data fifo underflow |
| 3 | width_adapt_error | Width adapter output fifo overflow |
| 4 | width_out_fifo_ovf | Width adapter data fifo underflow |
| 5 | width_adapt_datafifo_underflow | Width adapter data fifo overflow |
| 6 | width_adapt_datafifo_overflow | AXIS output meta fifo overflow |

### 2.43. jesd_input_channels.2.MuxControl

<table>
<tr><td><b>HW address:</b></td><td><code>0x180</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_2_MuxControl</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.2.MuxControl</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Selects which electronically programmable input channel to use, from up to 16.

<table>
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
    <td colspan="8" align="center">MuxControl[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 7:0 | MuxControl | Selects which electronically programmable input channel to use, from up to 16. |

### 2.44. jesd_input_channels.2.jesd_input_processor.length_of_second

<table>
<tr><td><b>HW address:</b></td><td><code>0x1c0</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_2_jesd_input_processor_length_of_second</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.2.jesd_input_processor.length_of_second</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Length of A Second for this channel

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
    <td colspan="8" align="center">length_of_second[31:24]</td>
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
    <td colspan="8" align="center">length_of_second[23:16]</td>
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
    <td colspan="8" align="center">length_of_second[15:8]</td>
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
    <td colspan="8" align="center">length_of_second[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | length_of_second | Length of A Second for this channel |

### 2.45. jesd_input_channels.2.jesd_input_processor.second_delay_time

<table>
<tr><td><b>HW address:</b></td><td><code>0x1c4</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x4</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_2_jesd_input_processor_second_delay_time</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.2.jesd_input_processor.second_delay_time</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Amount to delay a 1pps to align properly with frame structure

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
    <td colspan="8" align="center">second_delay_time[31:24]</td>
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
    <td colspan="8" align="center">second_delay_time[23:16]</td>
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
    <td colspan="8" align="center">second_delay_time[15:8]</td>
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
    <td colspan="8" align="center">second_delay_time[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | second_delay_time | Amount to delay a 1pps to align properly with frame structure |

### 2.46. jesd_input_channels.2.jesd_input_processor.stream_number

<table>
<tr><td><b>HW address:</b></td><td><code>0x1c8</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x8</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_2_jesd_input_processor_stream_number</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.2.jesd_input_processor.stream_number</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

The VITA49 Stream Number for this channel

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
    <td colspan="8" align="center">stream_number[31:24]</td>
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
    <td colspan="8" align="center">stream_number[23:16]</td>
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
    <td colspan="8" align="center">stream_number[15:8]</td>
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
    <td colspan="8" align="center">stream_number[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | stream_number | The VITA49 Stream Number for this channel |

### 2.47. jesd_input_channels.2.jesd_input_processor.epoch_sec

<table>
<tr><td><b>HW address:</b></td><td><code>0x1cc</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0xc</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_2_jesd_input_processor_epoch_sec</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.2.jesd_input_processor.epoch_sec</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

The VITA49 Second reference set to +1 from the current time, and then use start channel Reg to "Set the time".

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
    <td colspan="8" align="center">epoch_sec[31:24]</td>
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
    <td colspan="8" align="center">epoch_sec[23:16]</td>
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
    <td colspan="8" align="center">epoch_sec[15:8]</td>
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
    <td colspan="8" align="center">epoch_sec[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | epoch_sec | The VITA49 Second reference set to +1 from the current time, and then use start channel Reg to "Set the time". |

### 2.48. jesd_input_channels.2.jesd_input_processor.sync_sample_count

<table>
<tr><td><b>HW address:</b></td><td><code>0x1d0</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x10</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_2_jesd_input_processor_sync_sample_count</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.2.jesd_input_processor.sync_sample_count</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Initial Sample Count value on initial synchronization.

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
    <td colspan="8" align="center">sync_sample_count[63:56]</td>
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
    <td colspan="8" align="center">sync_sample_count[55:48]</td>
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
    <td colspan="8" align="center">sync_sample_count[47:40]</td>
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
    <td colspan="8" align="center">sync_sample_count[39:32]</td>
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
    <td colspan="8" align="center">sync_sample_count[31:24]</td>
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
    <td colspan="8" align="center">sync_sample_count[23:16]</td>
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
    <td colspan="8" align="center">sync_sample_count[15:8]</td>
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
    <td colspan="8" align="center">sync_sample_count[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 63:0 | sync_sample_count | Initial Sample Count value on initial synchronization. |

### 2.49. jesd_input_channels.2.jesd_input_processor.startchannel_reg

<table>
<tr><td><b>HW address:</b></td><td><code>0x1d8</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x18</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_2_jesd_input_processor_startchannel_reg</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.2.jesd_input_processor.startchannel_reg</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Fields necessary to start or end a channel and control sync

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
    <td colspan="8" align="center">delay_mux_reg[7:0]</td>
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
    <td>Enable_Input_Processor</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>pps_sync_req</td>
    <td>channel_changing_flag</td>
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
    <td colspan="8" align="center">fpga_channel_num[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 7:0 | fpga_channel_num | Channel Number to use internally on DBE |
| 8 | channel_changing_flag | set to '1' when channel is about to change, set to '0' (and set new channel number above) when channel change complete |
| 9 | pps_sync_req | Request Synchronization to 1pps to '1' when a pps sync is request, must be set at the bottom of a sec, about 1/2 sec before 1pps is expected |
| 15 | Enable_Input_Processor | Set to '1' by software to allow channels to start |
| 31:24 | delay_mux_reg | Single cycle delays to data within framing, use to realign miss-synced ADCs, should be 0 if ADCs have delay matched SYSref lines |

### 2.50. jesd_input_channels.2.jesd_input_processor.pps_error

<table>
<tr><td><b>HW address:</b></td><td><code>0x1dc</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_2_jesd_input_processor_pps_error</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.2.jesd_input_processor.pps_error</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Captured typically 1pps to indicate the error on the 1pps signal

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
    <td colspan="8" align="center">pps_error[31:24]</td>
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
    <td colspan="8" align="center">pps_error[23:16]</td>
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
    <td colspan="8" align="center">pps_error[15:8]</td>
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
    <td colspan="8" align="center">pps_error[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | pps_error | Captured typically 1pps to indicate the error on the 1pps signal |

### 2.51. jesd_input_channels.2.jesd_input_processor.frame_error_cnt

<table>
<tr><td><b>HW address:</b></td><td><code>0x1e0</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x20</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_2_jesd_input_processor_frame_error_cnt</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.2.jesd_input_processor.frame_error_cnt</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Indicates the number of Frame Errors that have occured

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
    <td colspan="8" align="center">frame_error_cnt[31:24]</td>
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
    <td colspan="8" align="center">frame_error_cnt[23:16]</td>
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
    <td colspan="8" align="center">frame_error_cnt[15:8]</td>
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
    <td colspan="8" align="center">frame_error_cnt[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | frame_error_cnt | Indicates the number of Frame Errors that have occured |

### 2.52. jesd_input_channels.2.jesd_input_processor.multi_frames_counter

<table>
<tr><td><b>HW address:</b></td><td><code>0x1e4</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x24</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_2_jesd_input_processor_multi_frames_counter</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.2.jesd_input_processor.multi_frames_counter</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Indicates the number of multiframes processed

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
    <td colspan="8" align="center">multi_frames_counter[31:24]</td>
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
    <td colspan="8" align="center">multi_frames_counter[23:16]</td>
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
    <td colspan="8" align="center">multi_frames_counter[15:8]</td>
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
    <td colspan="8" align="center">multi_frames_counter[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | multi_frames_counter | Indicates the number of multiframes processed |

### 2.53. jesd_input_channels.2.jesd_input_processor.j204_Errors

<table>
<tr><td><b>HW address:</b></td><td><code>0x1e8</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x28</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_2_jesd_input_processor_j204_Errors</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.2.jesd_input_processor.j204_Errors</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Error Flags and status monitors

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
    <td>meta_fifo_ovf</td>
    <td>channe_to_channel_frame_error</td>
    <td>frame_to_long_error</td>
    <td>pps_error_flag</td>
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
    <td colspan="8" align="center">pps_arrival_frame[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 7:0 | pps_arrival_frame | Tuning indicator for pps delay, should always be between 6-10 in normal operation |
| 16 | pps_error_flag | Indicates an Error has occured on 1pps |
| 17 | frame_to_long_error | Indicates a JESD Framining error has occurred |
| 18 | channe_to_channel_frame_error | Indicates the JESD Pre AXI FIFO Overflow has occurred |
| 19 | meta_fifo_ovf | Indicates the Packet Meta fifo has overflown |

### 2.54. jesd_input_channels.2.jesd_input_processor.axi_buffer_errors

<table>
<tr><td><b>HW address:</b></td><td><code>0x1ec</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x2c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_2_jesd_input_processor_axi_buffer_errors</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.2.jesd_input_processor.axi_buffer_errors</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Captured typically 1pps to indicate the error on the 1pps signal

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
    <td>width_adapt_datafifo_overflow</td>
    <td>width_adapt_datafifo_underflow</td>
    <td>width_out_fifo_ovf</td>
    <td>width_adapt_error</td>
    <td>predata_fifo_uf</td>
    <td>predata_fifo_ovf</td>
    <td>preout_fifo_ovf</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | preout_fifo_ovf | Indicates a width adaption error |
| 1 | predata_fifo_ovf | Indicates a preout fifo overflow |
| 2 | predata_fifo_uf | Indicates a pre-data fifo underflow |
| 3 | width_adapt_error | Width adapter output fifo overflow |
| 4 | width_out_fifo_ovf | Width adapter data fifo underflow |
| 5 | width_adapt_datafifo_underflow | Width adapter data fifo overflow |
| 6 | width_adapt_datafifo_overflow | AXIS output meta fifo overflow |

### 2.55. jesd_input_channels.3.MuxControl

<table>
<tr><td><b>HW address:</b></td><td><code>0x200</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_3_MuxControl</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.3.MuxControl</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Selects which electronically programmable input channel to use, from up to 16.

<table>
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
    <td colspan="8" align="center">MuxControl[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 7:0 | MuxControl | Selects which electronically programmable input channel to use, from up to 16. |

### 2.56. jesd_input_channels.3.jesd_input_processor.length_of_second

<table>
<tr><td><b>HW address:</b></td><td><code>0x240</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_3_jesd_input_processor_length_of_second</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.3.jesd_input_processor.length_of_second</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Length of A Second for this channel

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
    <td colspan="8" align="center">length_of_second[31:24]</td>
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
    <td colspan="8" align="center">length_of_second[23:16]</td>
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
    <td colspan="8" align="center">length_of_second[15:8]</td>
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
    <td colspan="8" align="center">length_of_second[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | length_of_second | Length of A Second for this channel |

### 2.57. jesd_input_channels.3.jesd_input_processor.second_delay_time

<table>
<tr><td><b>HW address:</b></td><td><code>0x244</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x4</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_3_jesd_input_processor_second_delay_time</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.3.jesd_input_processor.second_delay_time</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Amount to delay a 1pps to align properly with frame structure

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
    <td colspan="8" align="center">second_delay_time[31:24]</td>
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
    <td colspan="8" align="center">second_delay_time[23:16]</td>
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
    <td colspan="8" align="center">second_delay_time[15:8]</td>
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
    <td colspan="8" align="center">second_delay_time[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | second_delay_time | Amount to delay a 1pps to align properly with frame structure |

### 2.58. jesd_input_channels.3.jesd_input_processor.stream_number

<table>
<tr><td><b>HW address:</b></td><td><code>0x248</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x8</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_3_jesd_input_processor_stream_number</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.3.jesd_input_processor.stream_number</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

The VITA49 Stream Number for this channel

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
    <td colspan="8" align="center">stream_number[31:24]</td>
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
    <td colspan="8" align="center">stream_number[23:16]</td>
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
    <td colspan="8" align="center">stream_number[15:8]</td>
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
    <td colspan="8" align="center">stream_number[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | stream_number | The VITA49 Stream Number for this channel |

### 2.59. jesd_input_channels.3.jesd_input_processor.epoch_sec

<table>
<tr><td><b>HW address:</b></td><td><code>0x24c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0xc</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_3_jesd_input_processor_epoch_sec</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.3.jesd_input_processor.epoch_sec</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

The VITA49 Second reference set to +1 from the current time, and then use start channel Reg to "Set the time".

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
    <td colspan="8" align="center">epoch_sec[31:24]</td>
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
    <td colspan="8" align="center">epoch_sec[23:16]</td>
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
    <td colspan="8" align="center">epoch_sec[15:8]</td>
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
    <td colspan="8" align="center">epoch_sec[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | epoch_sec | The VITA49 Second reference set to +1 from the current time, and then use start channel Reg to "Set the time". |

### 2.60. jesd_input_channels.3.jesd_input_processor.sync_sample_count

<table>
<tr><td><b>HW address:</b></td><td><code>0x250</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x10</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_3_jesd_input_processor_sync_sample_count</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.3.jesd_input_processor.sync_sample_count</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Initial Sample Count value on initial synchronization.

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
    <td colspan="8" align="center">sync_sample_count[63:56]</td>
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
    <td colspan="8" align="center">sync_sample_count[55:48]</td>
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
    <td colspan="8" align="center">sync_sample_count[47:40]</td>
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
    <td colspan="8" align="center">sync_sample_count[39:32]</td>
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
    <td colspan="8" align="center">sync_sample_count[31:24]</td>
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
    <td colspan="8" align="center">sync_sample_count[23:16]</td>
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
    <td colspan="8" align="center">sync_sample_count[15:8]</td>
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
    <td colspan="8" align="center">sync_sample_count[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 63:0 | sync_sample_count | Initial Sample Count value on initial synchronization. |

### 2.61. jesd_input_channels.3.jesd_input_processor.startchannel_reg

<table>
<tr><td><b>HW address:</b></td><td><code>0x258</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x18</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_3_jesd_input_processor_startchannel_reg</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.3.jesd_input_processor.startchannel_reg</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Fields necessary to start or end a channel and control sync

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
    <td colspan="8" align="center">delay_mux_reg[7:0]</td>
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
    <td>Enable_Input_Processor</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>pps_sync_req</td>
    <td>channel_changing_flag</td>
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
    <td colspan="8" align="center">fpga_channel_num[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 7:0 | fpga_channel_num | Channel Number to use internally on DBE |
| 8 | channel_changing_flag | set to '1' when channel is about to change, set to '0' (and set new channel number above) when channel change complete |
| 9 | pps_sync_req | Request Synchronization to 1pps to '1' when a pps sync is request, must be set at the bottom of a sec, about 1/2 sec before 1pps is expected |
| 15 | Enable_Input_Processor | Set to '1' by software to allow channels to start |
| 31:24 | delay_mux_reg | Single cycle delays to data within framing, use to realign miss-synced ADCs, should be 0 if ADCs have delay matched SYSref lines |

### 2.62. jesd_input_channels.3.jesd_input_processor.pps_error

<table>
<tr><td><b>HW address:</b></td><td><code>0x25c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_3_jesd_input_processor_pps_error</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.3.jesd_input_processor.pps_error</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Captured typically 1pps to indicate the error on the 1pps signal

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
    <td colspan="8" align="center">pps_error[31:24]</td>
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
    <td colspan="8" align="center">pps_error[23:16]</td>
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
    <td colspan="8" align="center">pps_error[15:8]</td>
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
    <td colspan="8" align="center">pps_error[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | pps_error | Captured typically 1pps to indicate the error on the 1pps signal |

### 2.63. jesd_input_channels.3.jesd_input_processor.frame_error_cnt

<table>
<tr><td><b>HW address:</b></td><td><code>0x260</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x20</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_3_jesd_input_processor_frame_error_cnt</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.3.jesd_input_processor.frame_error_cnt</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Indicates the number of Frame Errors that have occured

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
    <td colspan="8" align="center">frame_error_cnt[31:24]</td>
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
    <td colspan="8" align="center">frame_error_cnt[23:16]</td>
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
    <td colspan="8" align="center">frame_error_cnt[15:8]</td>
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
    <td colspan="8" align="center">frame_error_cnt[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | frame_error_cnt | Indicates the number of Frame Errors that have occured |

### 2.64. jesd_input_channels.3.jesd_input_processor.multi_frames_counter

<table>
<tr><td><b>HW address:</b></td><td><code>0x264</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x24</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_3_jesd_input_processor_multi_frames_counter</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.3.jesd_input_processor.multi_frames_counter</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Indicates the number of multiframes processed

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
    <td colspan="8" align="center">multi_frames_counter[31:24]</td>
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
    <td colspan="8" align="center">multi_frames_counter[23:16]</td>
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
    <td colspan="8" align="center">multi_frames_counter[15:8]</td>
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
    <td colspan="8" align="center">multi_frames_counter[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | multi_frames_counter | Indicates the number of multiframes processed |

### 2.65. jesd_input_channels.3.jesd_input_processor.j204_Errors

<table>
<tr><td><b>HW address:</b></td><td><code>0x268</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x28</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_3_jesd_input_processor_j204_Errors</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.3.jesd_input_processor.j204_Errors</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Error Flags and status monitors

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
    <td>meta_fifo_ovf</td>
    <td>channe_to_channel_frame_error</td>
    <td>frame_to_long_error</td>
    <td>pps_error_flag</td>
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
    <td colspan="8" align="center">pps_arrival_frame[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 7:0 | pps_arrival_frame | Tuning indicator for pps delay, should always be between 6-10 in normal operation |
| 16 | pps_error_flag | Indicates an Error has occured on 1pps |
| 17 | frame_to_long_error | Indicates a JESD Framining error has occurred |
| 18 | channe_to_channel_frame_error | Indicates the JESD Pre AXI FIFO Overflow has occurred |
| 19 | meta_fifo_ovf | Indicates the Packet Meta fifo has overflown |

### 2.66. jesd_input_channels.3.jesd_input_processor.axi_buffer_errors

<table>
<tr><td><b>HW address:</b></td><td><code>0x26c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x2c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_3_jesd_input_processor_axi_buffer_errors</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.3.jesd_input_processor.axi_buffer_errors</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Captured typically 1pps to indicate the error on the 1pps signal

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
    <td>width_adapt_datafifo_overflow</td>
    <td>width_adapt_datafifo_underflow</td>
    <td>width_out_fifo_ovf</td>
    <td>width_adapt_error</td>
    <td>predata_fifo_uf</td>
    <td>predata_fifo_ovf</td>
    <td>preout_fifo_ovf</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | preout_fifo_ovf | Indicates a width adaption error |
| 1 | predata_fifo_ovf | Indicates a preout fifo overflow |
| 2 | predata_fifo_uf | Indicates a pre-data fifo underflow |
| 3 | width_adapt_error | Width adapter output fifo overflow |
| 4 | width_out_fifo_ovf | Width adapter data fifo underflow |
| 5 | width_adapt_datafifo_underflow | Width adapter data fifo overflow |
| 6 | width_adapt_datafifo_overflow | AXIS output meta fifo overflow |

### 2.67. jesd_input_channels.4.MuxControl

<table>
<tr><td><b>HW address:</b></td><td><code>0x280</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_4_MuxControl</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.4.MuxControl</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Selects which electronically programmable input channel to use, from up to 16.

<table>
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
    <td colspan="8" align="center">MuxControl[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 7:0 | MuxControl | Selects which electronically programmable input channel to use, from up to 16. |

### 2.68. jesd_input_channels.4.jesd_input_processor.length_of_second

<table>
<tr><td><b>HW address:</b></td><td><code>0x2c0</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_4_jesd_input_processor_length_of_second</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.4.jesd_input_processor.length_of_second</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Length of A Second for this channel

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
    <td colspan="8" align="center">length_of_second[31:24]</td>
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
    <td colspan="8" align="center">length_of_second[23:16]</td>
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
    <td colspan="8" align="center">length_of_second[15:8]</td>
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
    <td colspan="8" align="center">length_of_second[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | length_of_second | Length of A Second for this channel |

### 2.69. jesd_input_channels.4.jesd_input_processor.second_delay_time

<table>
<tr><td><b>HW address:</b></td><td><code>0x2c4</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x4</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_4_jesd_input_processor_second_delay_time</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.4.jesd_input_processor.second_delay_time</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Amount to delay a 1pps to align properly with frame structure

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
    <td colspan="8" align="center">second_delay_time[31:24]</td>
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
    <td colspan="8" align="center">second_delay_time[23:16]</td>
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
    <td colspan="8" align="center">second_delay_time[15:8]</td>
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
    <td colspan="8" align="center">second_delay_time[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | second_delay_time | Amount to delay a 1pps to align properly with frame structure |

### 2.70. jesd_input_channels.4.jesd_input_processor.stream_number

<table>
<tr><td><b>HW address:</b></td><td><code>0x2c8</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x8</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_4_jesd_input_processor_stream_number</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.4.jesd_input_processor.stream_number</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

The VITA49 Stream Number for this channel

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
    <td colspan="8" align="center">stream_number[31:24]</td>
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
    <td colspan="8" align="center">stream_number[23:16]</td>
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
    <td colspan="8" align="center">stream_number[15:8]</td>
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
    <td colspan="8" align="center">stream_number[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | stream_number | The VITA49 Stream Number for this channel |

### 2.71. jesd_input_channels.4.jesd_input_processor.epoch_sec

<table>
<tr><td><b>HW address:</b></td><td><code>0x2cc</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0xc</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_4_jesd_input_processor_epoch_sec</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.4.jesd_input_processor.epoch_sec</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

The VITA49 Second reference set to +1 from the current time, and then use start channel Reg to "Set the time".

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
    <td colspan="8" align="center">epoch_sec[31:24]</td>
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
    <td colspan="8" align="center">epoch_sec[23:16]</td>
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
    <td colspan="8" align="center">epoch_sec[15:8]</td>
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
    <td colspan="8" align="center">epoch_sec[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | epoch_sec | The VITA49 Second reference set to +1 from the current time, and then use start channel Reg to "Set the time". |

### 2.72. jesd_input_channels.4.jesd_input_processor.sync_sample_count

<table>
<tr><td><b>HW address:</b></td><td><code>0x2d0</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x10</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_4_jesd_input_processor_sync_sample_count</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.4.jesd_input_processor.sync_sample_count</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Initial Sample Count value on initial synchronization.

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
    <td colspan="8" align="center">sync_sample_count[63:56]</td>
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
    <td colspan="8" align="center">sync_sample_count[55:48]</td>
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
    <td colspan="8" align="center">sync_sample_count[47:40]</td>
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
    <td colspan="8" align="center">sync_sample_count[39:32]</td>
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
    <td colspan="8" align="center">sync_sample_count[31:24]</td>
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
    <td colspan="8" align="center">sync_sample_count[23:16]</td>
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
    <td colspan="8" align="center">sync_sample_count[15:8]</td>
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
    <td colspan="8" align="center">sync_sample_count[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 63:0 | sync_sample_count | Initial Sample Count value on initial synchronization. |

### 2.73. jesd_input_channels.4.jesd_input_processor.startchannel_reg

<table>
<tr><td><b>HW address:</b></td><td><code>0x2d8</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x18</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_4_jesd_input_processor_startchannel_reg</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.4.jesd_input_processor.startchannel_reg</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Fields necessary to start or end a channel and control sync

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
    <td colspan="8" align="center">delay_mux_reg[7:0]</td>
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
    <td>Enable_Input_Processor</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>pps_sync_req</td>
    <td>channel_changing_flag</td>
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
    <td colspan="8" align="center">fpga_channel_num[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 7:0 | fpga_channel_num | Channel Number to use internally on DBE |
| 8 | channel_changing_flag | set to '1' when channel is about to change, set to '0' (and set new channel number above) when channel change complete |
| 9 | pps_sync_req | Request Synchronization to 1pps to '1' when a pps sync is request, must be set at the bottom of a sec, about 1/2 sec before 1pps is expected |
| 15 | Enable_Input_Processor | Set to '1' by software to allow channels to start |
| 31:24 | delay_mux_reg | Single cycle delays to data within framing, use to realign miss-synced ADCs, should be 0 if ADCs have delay matched SYSref lines |

### 2.74. jesd_input_channels.4.jesd_input_processor.pps_error

<table>
<tr><td><b>HW address:</b></td><td><code>0x2dc</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_4_jesd_input_processor_pps_error</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.4.jesd_input_processor.pps_error</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Captured typically 1pps to indicate the error on the 1pps signal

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
    <td colspan="8" align="center">pps_error[31:24]</td>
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
    <td colspan="8" align="center">pps_error[23:16]</td>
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
    <td colspan="8" align="center">pps_error[15:8]</td>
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
    <td colspan="8" align="center">pps_error[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | pps_error | Captured typically 1pps to indicate the error on the 1pps signal |

### 2.75. jesd_input_channels.4.jesd_input_processor.frame_error_cnt

<table>
<tr><td><b>HW address:</b></td><td><code>0x2e0</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x20</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_4_jesd_input_processor_frame_error_cnt</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.4.jesd_input_processor.frame_error_cnt</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Indicates the number of Frame Errors that have occured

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
    <td colspan="8" align="center">frame_error_cnt[31:24]</td>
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
    <td colspan="8" align="center">frame_error_cnt[23:16]</td>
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
    <td colspan="8" align="center">frame_error_cnt[15:8]</td>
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
    <td colspan="8" align="center">frame_error_cnt[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | frame_error_cnt | Indicates the number of Frame Errors that have occured |

### 2.76. jesd_input_channels.4.jesd_input_processor.multi_frames_counter

<table>
<tr><td><b>HW address:</b></td><td><code>0x2e4</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x24</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_4_jesd_input_processor_multi_frames_counter</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.4.jesd_input_processor.multi_frames_counter</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Indicates the number of multiframes processed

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
    <td colspan="8" align="center">multi_frames_counter[31:24]</td>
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
    <td colspan="8" align="center">multi_frames_counter[23:16]</td>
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
    <td colspan="8" align="center">multi_frames_counter[15:8]</td>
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
    <td colspan="8" align="center">multi_frames_counter[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | multi_frames_counter | Indicates the number of multiframes processed |

### 2.77. jesd_input_channels.4.jesd_input_processor.j204_Errors

<table>
<tr><td><b>HW address:</b></td><td><code>0x2e8</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x28</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_4_jesd_input_processor_j204_Errors</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.4.jesd_input_processor.j204_Errors</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Error Flags and status monitors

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
    <td>meta_fifo_ovf</td>
    <td>channe_to_channel_frame_error</td>
    <td>frame_to_long_error</td>
    <td>pps_error_flag</td>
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
    <td colspan="8" align="center">pps_arrival_frame[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 7:0 | pps_arrival_frame | Tuning indicator for pps delay, should always be between 6-10 in normal operation |
| 16 | pps_error_flag | Indicates an Error has occured on 1pps |
| 17 | frame_to_long_error | Indicates a JESD Framining error has occurred |
| 18 | channe_to_channel_frame_error | Indicates the JESD Pre AXI FIFO Overflow has occurred |
| 19 | meta_fifo_ovf | Indicates the Packet Meta fifo has overflown |

### 2.78. jesd_input_channels.4.jesd_input_processor.axi_buffer_errors

<table>
<tr><td><b>HW address:</b></td><td><code>0x2ec</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x2c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_4_jesd_input_processor_axi_buffer_errors</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.4.jesd_input_processor.axi_buffer_errors</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Captured typically 1pps to indicate the error on the 1pps signal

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
    <td>width_adapt_datafifo_overflow</td>
    <td>width_adapt_datafifo_underflow</td>
    <td>width_out_fifo_ovf</td>
    <td>width_adapt_error</td>
    <td>predata_fifo_uf</td>
    <td>predata_fifo_ovf</td>
    <td>preout_fifo_ovf</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | preout_fifo_ovf | Indicates a width adaption error |
| 1 | predata_fifo_ovf | Indicates a preout fifo overflow |
| 2 | predata_fifo_uf | Indicates a pre-data fifo underflow |
| 3 | width_adapt_error | Width adapter output fifo overflow |
| 4 | width_out_fifo_ovf | Width adapter data fifo underflow |
| 5 | width_adapt_datafifo_underflow | Width adapter data fifo overflow |
| 6 | width_adapt_datafifo_overflow | AXIS output meta fifo overflow |

### 2.79. jesd_input_channels.5.MuxControl

<table>
<tr><td><b>HW address:</b></td><td><code>0x300</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_5_MuxControl</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.5.MuxControl</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Selects which electronically programmable input channel to use, from up to 16.

<table>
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
    <td colspan="8" align="center">MuxControl[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 7:0 | MuxControl | Selects which electronically programmable input channel to use, from up to 16. |

### 2.80. jesd_input_channels.5.jesd_input_processor.length_of_second

<table>
<tr><td><b>HW address:</b></td><td><code>0x340</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_5_jesd_input_processor_length_of_second</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.5.jesd_input_processor.length_of_second</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Length of A Second for this channel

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
    <td colspan="8" align="center">length_of_second[31:24]</td>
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
    <td colspan="8" align="center">length_of_second[23:16]</td>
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
    <td colspan="8" align="center">length_of_second[15:8]</td>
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
    <td colspan="8" align="center">length_of_second[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | length_of_second | Length of A Second for this channel |

### 2.81. jesd_input_channels.5.jesd_input_processor.second_delay_time

<table>
<tr><td><b>HW address:</b></td><td><code>0x344</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x4</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_5_jesd_input_processor_second_delay_time</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.5.jesd_input_processor.second_delay_time</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Amount to delay a 1pps to align properly with frame structure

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
    <td colspan="8" align="center">second_delay_time[31:24]</td>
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
    <td colspan="8" align="center">second_delay_time[23:16]</td>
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
    <td colspan="8" align="center">second_delay_time[15:8]</td>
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
    <td colspan="8" align="center">second_delay_time[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | second_delay_time | Amount to delay a 1pps to align properly with frame structure |

### 2.82. jesd_input_channels.5.jesd_input_processor.stream_number

<table>
<tr><td><b>HW address:</b></td><td><code>0x348</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x8</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_5_jesd_input_processor_stream_number</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.5.jesd_input_processor.stream_number</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

The VITA49 Stream Number for this channel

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
    <td colspan="8" align="center">stream_number[31:24]</td>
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
    <td colspan="8" align="center">stream_number[23:16]</td>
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
    <td colspan="8" align="center">stream_number[15:8]</td>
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
    <td colspan="8" align="center">stream_number[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | stream_number | The VITA49 Stream Number for this channel |

### 2.83. jesd_input_channels.5.jesd_input_processor.epoch_sec

<table>
<tr><td><b>HW address:</b></td><td><code>0x34c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0xc</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_5_jesd_input_processor_epoch_sec</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.5.jesd_input_processor.epoch_sec</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

The VITA49 Second reference set to +1 from the current time, and then use start channel Reg to "Set the time".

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
    <td colspan="8" align="center">epoch_sec[31:24]</td>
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
    <td colspan="8" align="center">epoch_sec[23:16]</td>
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
    <td colspan="8" align="center">epoch_sec[15:8]</td>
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
    <td colspan="8" align="center">epoch_sec[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | epoch_sec | The VITA49 Second reference set to +1 from the current time, and then use start channel Reg to "Set the time". |

### 2.84. jesd_input_channels.5.jesd_input_processor.sync_sample_count

<table>
<tr><td><b>HW address:</b></td><td><code>0x350</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x10</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_5_jesd_input_processor_sync_sample_count</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.5.jesd_input_processor.sync_sample_count</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Initial Sample Count value on initial synchronization.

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
    <td colspan="8" align="center">sync_sample_count[63:56]</td>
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
    <td colspan="8" align="center">sync_sample_count[55:48]</td>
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
    <td colspan="8" align="center">sync_sample_count[47:40]</td>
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
    <td colspan="8" align="center">sync_sample_count[39:32]</td>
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
    <td colspan="8" align="center">sync_sample_count[31:24]</td>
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
    <td colspan="8" align="center">sync_sample_count[23:16]</td>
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
    <td colspan="8" align="center">sync_sample_count[15:8]</td>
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
    <td colspan="8" align="center">sync_sample_count[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 63:0 | sync_sample_count | Initial Sample Count value on initial synchronization. |

### 2.85. jesd_input_channels.5.jesd_input_processor.startchannel_reg

<table>
<tr><td><b>HW address:</b></td><td><code>0x358</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x18</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_5_jesd_input_processor_startchannel_reg</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.5.jesd_input_processor.startchannel_reg</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Fields necessary to start or end a channel and control sync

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
    <td colspan="8" align="center">delay_mux_reg[7:0]</td>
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
    <td>Enable_Input_Processor</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>pps_sync_req</td>
    <td>channel_changing_flag</td>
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
    <td colspan="8" align="center">fpga_channel_num[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 7:0 | fpga_channel_num | Channel Number to use internally on DBE |
| 8 | channel_changing_flag | set to '1' when channel is about to change, set to '0' (and set new channel number above) when channel change complete |
| 9 | pps_sync_req | Request Synchronization to 1pps to '1' when a pps sync is request, must be set at the bottom of a sec, about 1/2 sec before 1pps is expected |
| 15 | Enable_Input_Processor | Set to '1' by software to allow channels to start |
| 31:24 | delay_mux_reg | Single cycle delays to data within framing, use to realign miss-synced ADCs, should be 0 if ADCs have delay matched SYSref lines |

### 2.86. jesd_input_channels.5.jesd_input_processor.pps_error

<table>
<tr><td><b>HW address:</b></td><td><code>0x35c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_5_jesd_input_processor_pps_error</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.5.jesd_input_processor.pps_error</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Captured typically 1pps to indicate the error on the 1pps signal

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
    <td colspan="8" align="center">pps_error[31:24]</td>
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
    <td colspan="8" align="center">pps_error[23:16]</td>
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
    <td colspan="8" align="center">pps_error[15:8]</td>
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
    <td colspan="8" align="center">pps_error[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | pps_error | Captured typically 1pps to indicate the error on the 1pps signal |

### 2.87. jesd_input_channels.5.jesd_input_processor.frame_error_cnt

<table>
<tr><td><b>HW address:</b></td><td><code>0x360</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x20</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_5_jesd_input_processor_frame_error_cnt</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.5.jesd_input_processor.frame_error_cnt</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Indicates the number of Frame Errors that have occured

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
    <td colspan="8" align="center">frame_error_cnt[31:24]</td>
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
    <td colspan="8" align="center">frame_error_cnt[23:16]</td>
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
    <td colspan="8" align="center">frame_error_cnt[15:8]</td>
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
    <td colspan="8" align="center">frame_error_cnt[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | frame_error_cnt | Indicates the number of Frame Errors that have occured |

### 2.88. jesd_input_channels.5.jesd_input_processor.multi_frames_counter

<table>
<tr><td><b>HW address:</b></td><td><code>0x364</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x24</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_5_jesd_input_processor_multi_frames_counter</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.5.jesd_input_processor.multi_frames_counter</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Indicates the number of multiframes processed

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
    <td colspan="8" align="center">multi_frames_counter[31:24]</td>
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
    <td colspan="8" align="center">multi_frames_counter[23:16]</td>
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
    <td colspan="8" align="center">multi_frames_counter[15:8]</td>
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
    <td colspan="8" align="center">multi_frames_counter[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | multi_frames_counter | Indicates the number of multiframes processed |

### 2.89. jesd_input_channels.5.jesd_input_processor.j204_Errors

<table>
<tr><td><b>HW address:</b></td><td><code>0x368</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x28</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_5_jesd_input_processor_j204_Errors</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.5.jesd_input_processor.j204_Errors</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Error Flags and status monitors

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
    <td>meta_fifo_ovf</td>
    <td>channe_to_channel_frame_error</td>
    <td>frame_to_long_error</td>
    <td>pps_error_flag</td>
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
    <td colspan="8" align="center">pps_arrival_frame[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 7:0 | pps_arrival_frame | Tuning indicator for pps delay, should always be between 6-10 in normal operation |
| 16 | pps_error_flag | Indicates an Error has occured on 1pps |
| 17 | frame_to_long_error | Indicates a JESD Framining error has occurred |
| 18 | channe_to_channel_frame_error | Indicates the JESD Pre AXI FIFO Overflow has occurred |
| 19 | meta_fifo_ovf | Indicates the Packet Meta fifo has overflown |

### 2.90. jesd_input_channels.5.jesd_input_processor.axi_buffer_errors

<table>
<tr><td><b>HW address:</b></td><td><code>0x36c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x2c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_5_jesd_input_processor_axi_buffer_errors</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.5.jesd_input_processor.axi_buffer_errors</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Captured typically 1pps to indicate the error on the 1pps signal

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
    <td>width_adapt_datafifo_overflow</td>
    <td>width_adapt_datafifo_underflow</td>
    <td>width_out_fifo_ovf</td>
    <td>width_adapt_error</td>
    <td>predata_fifo_uf</td>
    <td>predata_fifo_ovf</td>
    <td>preout_fifo_ovf</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | preout_fifo_ovf | Indicates a width adaption error |
| 1 | predata_fifo_ovf | Indicates a preout fifo overflow |
| 2 | predata_fifo_uf | Indicates a pre-data fifo underflow |
| 3 | width_adapt_error | Width adapter output fifo overflow |
| 4 | width_out_fifo_ovf | Width adapter data fifo underflow |
| 5 | width_adapt_datafifo_underflow | Width adapter data fifo overflow |
| 6 | width_adapt_datafifo_overflow | AXIS output meta fifo overflow |

### 2.91. jesd_input_channels.6.MuxControl

<table>
<tr><td><b>HW address:</b></td><td><code>0x380</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_6_MuxControl</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.6.MuxControl</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Selects which electronically programmable input channel to use, from up to 16.

<table>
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
    <td colspan="8" align="center">MuxControl[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 7:0 | MuxControl | Selects which electronically programmable input channel to use, from up to 16. |

### 2.92. jesd_input_channels.6.jesd_input_processor.length_of_second

<table>
<tr><td><b>HW address:</b></td><td><code>0x3c0</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_6_jesd_input_processor_length_of_second</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.6.jesd_input_processor.length_of_second</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Length of A Second for this channel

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
    <td colspan="8" align="center">length_of_second[31:24]</td>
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
    <td colspan="8" align="center">length_of_second[23:16]</td>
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
    <td colspan="8" align="center">length_of_second[15:8]</td>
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
    <td colspan="8" align="center">length_of_second[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | length_of_second | Length of A Second for this channel |

### 2.93. jesd_input_channels.6.jesd_input_processor.second_delay_time

<table>
<tr><td><b>HW address:</b></td><td><code>0x3c4</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x4</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_6_jesd_input_processor_second_delay_time</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.6.jesd_input_processor.second_delay_time</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Amount to delay a 1pps to align properly with frame structure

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
    <td colspan="8" align="center">second_delay_time[31:24]</td>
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
    <td colspan="8" align="center">second_delay_time[23:16]</td>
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
    <td colspan="8" align="center">second_delay_time[15:8]</td>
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
    <td colspan="8" align="center">second_delay_time[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | second_delay_time | Amount to delay a 1pps to align properly with frame structure |

### 2.94. jesd_input_channels.6.jesd_input_processor.stream_number

<table>
<tr><td><b>HW address:</b></td><td><code>0x3c8</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x8</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_6_jesd_input_processor_stream_number</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.6.jesd_input_processor.stream_number</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

The VITA49 Stream Number for this channel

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
    <td colspan="8" align="center">stream_number[31:24]</td>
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
    <td colspan="8" align="center">stream_number[23:16]</td>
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
    <td colspan="8" align="center">stream_number[15:8]</td>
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
    <td colspan="8" align="center">stream_number[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | stream_number | The VITA49 Stream Number for this channel |

### 2.95. jesd_input_channels.6.jesd_input_processor.epoch_sec

<table>
<tr><td><b>HW address:</b></td><td><code>0x3cc</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0xc</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_6_jesd_input_processor_epoch_sec</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.6.jesd_input_processor.epoch_sec</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

The VITA49 Second reference set to +1 from the current time, and then use start channel Reg to "Set the time".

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
    <td colspan="8" align="center">epoch_sec[31:24]</td>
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
    <td colspan="8" align="center">epoch_sec[23:16]</td>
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
    <td colspan="8" align="center">epoch_sec[15:8]</td>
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
    <td colspan="8" align="center">epoch_sec[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | epoch_sec | The VITA49 Second reference set to +1 from the current time, and then use start channel Reg to "Set the time". |

### 2.96. jesd_input_channels.6.jesd_input_processor.sync_sample_count

<table>
<tr><td><b>HW address:</b></td><td><code>0x3d0</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x10</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_6_jesd_input_processor_sync_sample_count</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.6.jesd_input_processor.sync_sample_count</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Initial Sample Count value on initial synchronization.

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
    <td colspan="8" align="center">sync_sample_count[63:56]</td>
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
    <td colspan="8" align="center">sync_sample_count[55:48]</td>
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
    <td colspan="8" align="center">sync_sample_count[47:40]</td>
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
    <td colspan="8" align="center">sync_sample_count[39:32]</td>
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
    <td colspan="8" align="center">sync_sample_count[31:24]</td>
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
    <td colspan="8" align="center">sync_sample_count[23:16]</td>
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
    <td colspan="8" align="center">sync_sample_count[15:8]</td>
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
    <td colspan="8" align="center">sync_sample_count[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 63:0 | sync_sample_count | Initial Sample Count value on initial synchronization. |

### 2.97. jesd_input_channels.6.jesd_input_processor.startchannel_reg

<table>
<tr><td><b>HW address:</b></td><td><code>0x3d8</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x18</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_6_jesd_input_processor_startchannel_reg</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.6.jesd_input_processor.startchannel_reg</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Fields necessary to start or end a channel and control sync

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
    <td colspan="8" align="center">delay_mux_reg[7:0]</td>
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
    <td>Enable_Input_Processor</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>pps_sync_req</td>
    <td>channel_changing_flag</td>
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
    <td colspan="8" align="center">fpga_channel_num[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 7:0 | fpga_channel_num | Channel Number to use internally on DBE |
| 8 | channel_changing_flag | set to '1' when channel is about to change, set to '0' (and set new channel number above) when channel change complete |
| 9 | pps_sync_req | Request Synchronization to 1pps to '1' when a pps sync is request, must be set at the bottom of a sec, about 1/2 sec before 1pps is expected |
| 15 | Enable_Input_Processor | Set to '1' by software to allow channels to start |
| 31:24 | delay_mux_reg | Single cycle delays to data within framing, use to realign miss-synced ADCs, should be 0 if ADCs have delay matched SYSref lines |

### 2.98. jesd_input_channels.6.jesd_input_processor.pps_error

<table>
<tr><td><b>HW address:</b></td><td><code>0x3dc</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_6_jesd_input_processor_pps_error</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.6.jesd_input_processor.pps_error</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Captured typically 1pps to indicate the error on the 1pps signal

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
    <td colspan="8" align="center">pps_error[31:24]</td>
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
    <td colspan="8" align="center">pps_error[23:16]</td>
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
    <td colspan="8" align="center">pps_error[15:8]</td>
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
    <td colspan="8" align="center">pps_error[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | pps_error | Captured typically 1pps to indicate the error on the 1pps signal |

### 2.99. jesd_input_channels.6.jesd_input_processor.frame_error_cnt

<table>
<tr><td><b>HW address:</b></td><td><code>0x3e0</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x20</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_6_jesd_input_processor_frame_error_cnt</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.6.jesd_input_processor.frame_error_cnt</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Indicates the number of Frame Errors that have occured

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
    <td colspan="8" align="center">frame_error_cnt[31:24]</td>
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
    <td colspan="8" align="center">frame_error_cnt[23:16]</td>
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
    <td colspan="8" align="center">frame_error_cnt[15:8]</td>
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
    <td colspan="8" align="center">frame_error_cnt[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | frame_error_cnt | Indicates the number of Frame Errors that have occured |

### 2.100. jesd_input_channels.6.jesd_input_processor.multi_frames_counter

<table>
<tr><td><b>HW address:</b></td><td><code>0x3e4</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x24</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_6_jesd_input_processor_multi_frames_counter</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.6.jesd_input_processor.multi_frames_counter</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Indicates the number of multiframes processed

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
    <td colspan="8" align="center">multi_frames_counter[31:24]</td>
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
    <td colspan="8" align="center">multi_frames_counter[23:16]</td>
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
    <td colspan="8" align="center">multi_frames_counter[15:8]</td>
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
    <td colspan="8" align="center">multi_frames_counter[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | multi_frames_counter | Indicates the number of multiframes processed |

### 2.101. jesd_input_channels.6.jesd_input_processor.j204_Errors

<table>
<tr><td><b>HW address:</b></td><td><code>0x3e8</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x28</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_6_jesd_input_processor_j204_Errors</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.6.jesd_input_processor.j204_Errors</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Error Flags and status monitors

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
    <td>meta_fifo_ovf</td>
    <td>channe_to_channel_frame_error</td>
    <td>frame_to_long_error</td>
    <td>pps_error_flag</td>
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
    <td colspan="8" align="center">pps_arrival_frame[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 7:0 | pps_arrival_frame | Tuning indicator for pps delay, should always be between 6-10 in normal operation |
| 16 | pps_error_flag | Indicates an Error has occured on 1pps |
| 17 | frame_to_long_error | Indicates a JESD Framining error has occurred |
| 18 | channe_to_channel_frame_error | Indicates the JESD Pre AXI FIFO Overflow has occurred |
| 19 | meta_fifo_ovf | Indicates the Packet Meta fifo has overflown |

### 2.102. jesd_input_channels.6.jesd_input_processor.axi_buffer_errors

<table>
<tr><td><b>HW address:</b></td><td><code>0x3ec</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x2c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_6_jesd_input_processor_axi_buffer_errors</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.6.jesd_input_processor.axi_buffer_errors</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Captured typically 1pps to indicate the error on the 1pps signal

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
    <td>width_adapt_datafifo_overflow</td>
    <td>width_adapt_datafifo_underflow</td>
    <td>width_out_fifo_ovf</td>
    <td>width_adapt_error</td>
    <td>predata_fifo_uf</td>
    <td>predata_fifo_ovf</td>
    <td>preout_fifo_ovf</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | preout_fifo_ovf | Indicates a width adaption error |
| 1 | predata_fifo_ovf | Indicates a preout fifo overflow |
| 2 | predata_fifo_uf | Indicates a pre-data fifo underflow |
| 3 | width_adapt_error | Width adapter output fifo overflow |
| 4 | width_out_fifo_ovf | Width adapter data fifo underflow |
| 5 | width_adapt_datafifo_underflow | Width adapter data fifo overflow |
| 6 | width_adapt_datafifo_overflow | AXIS output meta fifo overflow |

### 2.103. jesd_input_channels.7.MuxControl

<table>
<tr><td><b>HW address:</b></td><td><code>0x400</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_7_MuxControl</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.7.MuxControl</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Selects which electronically programmable input channel to use, from up to 16.

<table>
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
    <td colspan="8" align="center">MuxControl[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 7:0 | MuxControl | Selects which electronically programmable input channel to use, from up to 16. |

### 2.104. jesd_input_channels.7.jesd_input_processor.length_of_second

<table>
<tr><td><b>HW address:</b></td><td><code>0x440</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_7_jesd_input_processor_length_of_second</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.7.jesd_input_processor.length_of_second</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Length of A Second for this channel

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
    <td colspan="8" align="center">length_of_second[31:24]</td>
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
    <td colspan="8" align="center">length_of_second[23:16]</td>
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
    <td colspan="8" align="center">length_of_second[15:8]</td>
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
    <td colspan="8" align="center">length_of_second[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | length_of_second | Length of A Second for this channel |

### 2.105. jesd_input_channels.7.jesd_input_processor.second_delay_time

<table>
<tr><td><b>HW address:</b></td><td><code>0x444</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x4</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_7_jesd_input_processor_second_delay_time</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.7.jesd_input_processor.second_delay_time</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Amount to delay a 1pps to align properly with frame structure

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
    <td colspan="8" align="center">second_delay_time[31:24]</td>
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
    <td colspan="8" align="center">second_delay_time[23:16]</td>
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
    <td colspan="8" align="center">second_delay_time[15:8]</td>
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
    <td colspan="8" align="center">second_delay_time[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | second_delay_time | Amount to delay a 1pps to align properly with frame structure |

### 2.106. jesd_input_channels.7.jesd_input_processor.stream_number

<table>
<tr><td><b>HW address:</b></td><td><code>0x448</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x8</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_7_jesd_input_processor_stream_number</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.7.jesd_input_processor.stream_number</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

The VITA49 Stream Number for this channel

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
    <td colspan="8" align="center">stream_number[31:24]</td>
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
    <td colspan="8" align="center">stream_number[23:16]</td>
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
    <td colspan="8" align="center">stream_number[15:8]</td>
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
    <td colspan="8" align="center">stream_number[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | stream_number | The VITA49 Stream Number for this channel |

### 2.107. jesd_input_channels.7.jesd_input_processor.epoch_sec

<table>
<tr><td><b>HW address:</b></td><td><code>0x44c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0xc</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_7_jesd_input_processor_epoch_sec</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.7.jesd_input_processor.epoch_sec</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

The VITA49 Second reference set to +1 from the current time, and then use start channel Reg to "Set the time".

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
    <td colspan="8" align="center">epoch_sec[31:24]</td>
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
    <td colspan="8" align="center">epoch_sec[23:16]</td>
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
    <td colspan="8" align="center">epoch_sec[15:8]</td>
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
    <td colspan="8" align="center">epoch_sec[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | epoch_sec | The VITA49 Second reference set to +1 from the current time, and then use start channel Reg to "Set the time". |

### 2.108. jesd_input_channels.7.jesd_input_processor.sync_sample_count

<table>
<tr><td><b>HW address:</b></td><td><code>0x450</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x10</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_7_jesd_input_processor_sync_sample_count</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.7.jesd_input_processor.sync_sample_count</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Initial Sample Count value on initial synchronization.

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
    <td colspan="8" align="center">sync_sample_count[63:56]</td>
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
    <td colspan="8" align="center">sync_sample_count[55:48]</td>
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
    <td colspan="8" align="center">sync_sample_count[47:40]</td>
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
    <td colspan="8" align="center">sync_sample_count[39:32]</td>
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
    <td colspan="8" align="center">sync_sample_count[31:24]</td>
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
    <td colspan="8" align="center">sync_sample_count[23:16]</td>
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
    <td colspan="8" align="center">sync_sample_count[15:8]</td>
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
    <td colspan="8" align="center">sync_sample_count[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 63:0 | sync_sample_count | Initial Sample Count value on initial synchronization. |

### 2.109. jesd_input_channels.7.jesd_input_processor.startchannel_reg

<table>
<tr><td><b>HW address:</b></td><td><code>0x458</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x18</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_7_jesd_input_processor_startchannel_reg</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.7.jesd_input_processor.startchannel_reg</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Fields necessary to start or end a channel and control sync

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
    <td colspan="8" align="center">delay_mux_reg[7:0]</td>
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
    <td>Enable_Input_Processor</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>pps_sync_req</td>
    <td>channel_changing_flag</td>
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
    <td colspan="8" align="center">fpga_channel_num[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 7:0 | fpga_channel_num | Channel Number to use internally on DBE |
| 8 | channel_changing_flag | set to '1' when channel is about to change, set to '0' (and set new channel number above) when channel change complete |
| 9 | pps_sync_req | Request Synchronization to 1pps to '1' when a pps sync is request, must be set at the bottom of a sec, about 1/2 sec before 1pps is expected |
| 15 | Enable_Input_Processor | Set to '1' by software to allow channels to start |
| 31:24 | delay_mux_reg | Single cycle delays to data within framing, use to realign miss-synced ADCs, should be 0 if ADCs have delay matched SYSref lines |

### 2.110. jesd_input_channels.7.jesd_input_processor.pps_error

<table>
<tr><td><b>HW address:</b></td><td><code>0x45c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_7_jesd_input_processor_pps_error</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.7.jesd_input_processor.pps_error</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Captured typically 1pps to indicate the error on the 1pps signal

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
    <td colspan="8" align="center">pps_error[31:24]</td>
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
    <td colspan="8" align="center">pps_error[23:16]</td>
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
    <td colspan="8" align="center">pps_error[15:8]</td>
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
    <td colspan="8" align="center">pps_error[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | pps_error | Captured typically 1pps to indicate the error on the 1pps signal |

### 2.111. jesd_input_channels.7.jesd_input_processor.frame_error_cnt

<table>
<tr><td><b>HW address:</b></td><td><code>0x460</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x20</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_7_jesd_input_processor_frame_error_cnt</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.7.jesd_input_processor.frame_error_cnt</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Indicates the number of Frame Errors that have occured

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
    <td colspan="8" align="center">frame_error_cnt[31:24]</td>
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
    <td colspan="8" align="center">frame_error_cnt[23:16]</td>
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
    <td colspan="8" align="center">frame_error_cnt[15:8]</td>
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
    <td colspan="8" align="center">frame_error_cnt[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | frame_error_cnt | Indicates the number of Frame Errors that have occured |

### 2.112. jesd_input_channels.7.jesd_input_processor.multi_frames_counter

<table>
<tr><td><b>HW address:</b></td><td><code>0x464</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x24</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_7_jesd_input_processor_multi_frames_counter</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.7.jesd_input_processor.multi_frames_counter</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Indicates the number of multiframes processed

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
    <td colspan="8" align="center">multi_frames_counter[31:24]</td>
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
    <td colspan="8" align="center">multi_frames_counter[23:16]</td>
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
    <td colspan="8" align="center">multi_frames_counter[15:8]</td>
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
    <td colspan="8" align="center">multi_frames_counter[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | multi_frames_counter | Indicates the number of multiframes processed |

### 2.113. jesd_input_channels.7.jesd_input_processor.j204_Errors

<table>
<tr><td><b>HW address:</b></td><td><code>0x468</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x28</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_7_jesd_input_processor_j204_Errors</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.7.jesd_input_processor.j204_Errors</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Error Flags and status monitors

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
    <td>meta_fifo_ovf</td>
    <td>channe_to_channel_frame_error</td>
    <td>frame_to_long_error</td>
    <td>pps_error_flag</td>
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
    <td colspan="8" align="center">pps_arrival_frame[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 7:0 | pps_arrival_frame | Tuning indicator for pps delay, should always be between 6-10 in normal operation |
| 16 | pps_error_flag | Indicates an Error has occured on 1pps |
| 17 | frame_to_long_error | Indicates a JESD Framining error has occurred |
| 18 | channe_to_channel_frame_error | Indicates the JESD Pre AXI FIFO Overflow has occurred |
| 19 | meta_fifo_ovf | Indicates the Packet Meta fifo has overflown |

### 2.114. jesd_input_channels.7.jesd_input_processor.axi_buffer_errors

<table>
<tr><td><b>HW address:</b></td><td><code>0x46c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x2c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_7_jesd_input_processor_axi_buffer_errors</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.7.jesd_input_processor.axi_buffer_errors</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Captured typically 1pps to indicate the error on the 1pps signal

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
    <td>width_adapt_datafifo_overflow</td>
    <td>width_adapt_datafifo_underflow</td>
    <td>width_out_fifo_ovf</td>
    <td>width_adapt_error</td>
    <td>predata_fifo_uf</td>
    <td>predata_fifo_ovf</td>
    <td>preout_fifo_ovf</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | preout_fifo_ovf | Indicates a width adaption error |
| 1 | predata_fifo_ovf | Indicates a preout fifo overflow |
| 2 | predata_fifo_uf | Indicates a pre-data fifo underflow |
| 3 | width_adapt_error | Width adapter output fifo overflow |
| 4 | width_out_fifo_ovf | Width adapter data fifo underflow |
| 5 | width_adapt_datafifo_underflow | Width adapter data fifo overflow |
| 6 | width_adapt_datafifo_overflow | AXIS output meta fifo overflow |

### 2.115. jesd_input_channels.8.MuxControl

<table>
<tr><td><b>HW address:</b></td><td><code>0x480</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_8_MuxControl</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.8.MuxControl</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Selects which electronically programmable input channel to use, from up to 16.

<table>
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
    <td colspan="8" align="center">MuxControl[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 7:0 | MuxControl | Selects which electronically programmable input channel to use, from up to 16. |

### 2.116. jesd_input_channels.8.jesd_input_processor.length_of_second

<table>
<tr><td><b>HW address:</b></td><td><code>0x4c0</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_8_jesd_input_processor_length_of_second</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.8.jesd_input_processor.length_of_second</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Length of A Second for this channel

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
    <td colspan="8" align="center">length_of_second[31:24]</td>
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
    <td colspan="8" align="center">length_of_second[23:16]</td>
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
    <td colspan="8" align="center">length_of_second[15:8]</td>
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
    <td colspan="8" align="center">length_of_second[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | length_of_second | Length of A Second for this channel |

### 2.117. jesd_input_channels.8.jesd_input_processor.second_delay_time

<table>
<tr><td><b>HW address:</b></td><td><code>0x4c4</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x4</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_8_jesd_input_processor_second_delay_time</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.8.jesd_input_processor.second_delay_time</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Amount to delay a 1pps to align properly with frame structure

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
    <td colspan="8" align="center">second_delay_time[31:24]</td>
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
    <td colspan="8" align="center">second_delay_time[23:16]</td>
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
    <td colspan="8" align="center">second_delay_time[15:8]</td>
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
    <td colspan="8" align="center">second_delay_time[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | second_delay_time | Amount to delay a 1pps to align properly with frame structure |

### 2.118. jesd_input_channels.8.jesd_input_processor.stream_number

<table>
<tr><td><b>HW address:</b></td><td><code>0x4c8</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x8</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_8_jesd_input_processor_stream_number</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.8.jesd_input_processor.stream_number</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

The VITA49 Stream Number for this channel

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
    <td colspan="8" align="center">stream_number[31:24]</td>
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
    <td colspan="8" align="center">stream_number[23:16]</td>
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
    <td colspan="8" align="center">stream_number[15:8]</td>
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
    <td colspan="8" align="center">stream_number[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | stream_number | The VITA49 Stream Number for this channel |

### 2.119. jesd_input_channels.8.jesd_input_processor.epoch_sec

<table>
<tr><td><b>HW address:</b></td><td><code>0x4cc</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0xc</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_8_jesd_input_processor_epoch_sec</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.8.jesd_input_processor.epoch_sec</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

The VITA49 Second reference set to +1 from the current time, and then use start channel Reg to "Set the time".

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
    <td colspan="8" align="center">epoch_sec[31:24]</td>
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
    <td colspan="8" align="center">epoch_sec[23:16]</td>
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
    <td colspan="8" align="center">epoch_sec[15:8]</td>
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
    <td colspan="8" align="center">epoch_sec[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | epoch_sec | The VITA49 Second reference set to +1 from the current time, and then use start channel Reg to "Set the time". |

### 2.120. jesd_input_channels.8.jesd_input_processor.sync_sample_count

<table>
<tr><td><b>HW address:</b></td><td><code>0x4d0</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x10</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_8_jesd_input_processor_sync_sample_count</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.8.jesd_input_processor.sync_sample_count</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Initial Sample Count value on initial synchronization.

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
    <td colspan="8" align="center">sync_sample_count[63:56]</td>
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
    <td colspan="8" align="center">sync_sample_count[55:48]</td>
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
    <td colspan="8" align="center">sync_sample_count[47:40]</td>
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
    <td colspan="8" align="center">sync_sample_count[39:32]</td>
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
    <td colspan="8" align="center">sync_sample_count[31:24]</td>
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
    <td colspan="8" align="center">sync_sample_count[23:16]</td>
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
    <td colspan="8" align="center">sync_sample_count[15:8]</td>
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
    <td colspan="8" align="center">sync_sample_count[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 63:0 | sync_sample_count | Initial Sample Count value on initial synchronization. |

### 2.121. jesd_input_channels.8.jesd_input_processor.startchannel_reg

<table>
<tr><td><b>HW address:</b></td><td><code>0x4d8</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x18</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_8_jesd_input_processor_startchannel_reg</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.8.jesd_input_processor.startchannel_reg</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Fields necessary to start or end a channel and control sync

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
    <td colspan="8" align="center">delay_mux_reg[7:0]</td>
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
    <td>Enable_Input_Processor</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>pps_sync_req</td>
    <td>channel_changing_flag</td>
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
    <td colspan="8" align="center">fpga_channel_num[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 7:0 | fpga_channel_num | Channel Number to use internally on DBE |
| 8 | channel_changing_flag | set to '1' when channel is about to change, set to '0' (and set new channel number above) when channel change complete |
| 9 | pps_sync_req | Request Synchronization to 1pps to '1' when a pps sync is request, must be set at the bottom of a sec, about 1/2 sec before 1pps is expected |
| 15 | Enable_Input_Processor | Set to '1' by software to allow channels to start |
| 31:24 | delay_mux_reg | Single cycle delays to data within framing, use to realign miss-synced ADCs, should be 0 if ADCs have delay matched SYSref lines |

### 2.122. jesd_input_channels.8.jesd_input_processor.pps_error

<table>
<tr><td><b>HW address:</b></td><td><code>0x4dc</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_8_jesd_input_processor_pps_error</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.8.jesd_input_processor.pps_error</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Captured typically 1pps to indicate the error on the 1pps signal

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
    <td colspan="8" align="center">pps_error[31:24]</td>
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
    <td colspan="8" align="center">pps_error[23:16]</td>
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
    <td colspan="8" align="center">pps_error[15:8]</td>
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
    <td colspan="8" align="center">pps_error[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | pps_error | Captured typically 1pps to indicate the error on the 1pps signal |

### 2.123. jesd_input_channels.8.jesd_input_processor.frame_error_cnt

<table>
<tr><td><b>HW address:</b></td><td><code>0x4e0</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x20</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_8_jesd_input_processor_frame_error_cnt</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.8.jesd_input_processor.frame_error_cnt</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Indicates the number of Frame Errors that have occured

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
    <td colspan="8" align="center">frame_error_cnt[31:24]</td>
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
    <td colspan="8" align="center">frame_error_cnt[23:16]</td>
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
    <td colspan="8" align="center">frame_error_cnt[15:8]</td>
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
    <td colspan="8" align="center">frame_error_cnt[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | frame_error_cnt | Indicates the number of Frame Errors that have occured |

### 2.124. jesd_input_channels.8.jesd_input_processor.multi_frames_counter

<table>
<tr><td><b>HW address:</b></td><td><code>0x4e4</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x24</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_8_jesd_input_processor_multi_frames_counter</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.8.jesd_input_processor.multi_frames_counter</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Indicates the number of multiframes processed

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
    <td colspan="8" align="center">multi_frames_counter[31:24]</td>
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
    <td colspan="8" align="center">multi_frames_counter[23:16]</td>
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
    <td colspan="8" align="center">multi_frames_counter[15:8]</td>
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
    <td colspan="8" align="center">multi_frames_counter[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | multi_frames_counter | Indicates the number of multiframes processed |

### 2.125. jesd_input_channels.8.jesd_input_processor.j204_Errors

<table>
<tr><td><b>HW address:</b></td><td><code>0x4e8</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x28</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_8_jesd_input_processor_j204_Errors</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.8.jesd_input_processor.j204_Errors</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Error Flags and status monitors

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
    <td>meta_fifo_ovf</td>
    <td>channe_to_channel_frame_error</td>
    <td>frame_to_long_error</td>
    <td>pps_error_flag</td>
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
    <td colspan="8" align="center">pps_arrival_frame[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 7:0 | pps_arrival_frame | Tuning indicator for pps delay, should always be between 6-10 in normal operation |
| 16 | pps_error_flag | Indicates an Error has occured on 1pps |
| 17 | frame_to_long_error | Indicates a JESD Framining error has occurred |
| 18 | channe_to_channel_frame_error | Indicates the JESD Pre AXI FIFO Overflow has occurred |
| 19 | meta_fifo_ovf | Indicates the Packet Meta fifo has overflown |

### 2.126. jesd_input_channels.8.jesd_input_processor.axi_buffer_errors

<table>
<tr><td><b>HW address:</b></td><td><code>0x4ec</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x2c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_8_jesd_input_processor_axi_buffer_errors</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.8.jesd_input_processor.axi_buffer_errors</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Captured typically 1pps to indicate the error on the 1pps signal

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
    <td>width_adapt_datafifo_overflow</td>
    <td>width_adapt_datafifo_underflow</td>
    <td>width_out_fifo_ovf</td>
    <td>width_adapt_error</td>
    <td>predata_fifo_uf</td>
    <td>predata_fifo_ovf</td>
    <td>preout_fifo_ovf</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | preout_fifo_ovf | Indicates a width adaption error |
| 1 | predata_fifo_ovf | Indicates a preout fifo overflow |
| 2 | predata_fifo_uf | Indicates a pre-data fifo underflow |
| 3 | width_adapt_error | Width adapter output fifo overflow |
| 4 | width_out_fifo_ovf | Width adapter data fifo underflow |
| 5 | width_adapt_datafifo_underflow | Width adapter data fifo overflow |
| 6 | width_adapt_datafifo_overflow | AXIS output meta fifo overflow |

### 2.127. jesd_input_channels.9.MuxControl

<table>
<tr><td><b>HW address:</b></td><td><code>0x500</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_9_MuxControl</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.9.MuxControl</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Selects which electronically programmable input channel to use, from up to 16.

<table>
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
    <td colspan="8" align="center">MuxControl[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 7:0 | MuxControl | Selects which electronically programmable input channel to use, from up to 16. |

### 2.128. jesd_input_channels.9.jesd_input_processor.length_of_second

<table>
<tr><td><b>HW address:</b></td><td><code>0x540</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_9_jesd_input_processor_length_of_second</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.9.jesd_input_processor.length_of_second</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Length of A Second for this channel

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
    <td colspan="8" align="center">length_of_second[31:24]</td>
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
    <td colspan="8" align="center">length_of_second[23:16]</td>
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
    <td colspan="8" align="center">length_of_second[15:8]</td>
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
    <td colspan="8" align="center">length_of_second[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | length_of_second | Length of A Second for this channel |

### 2.129. jesd_input_channels.9.jesd_input_processor.second_delay_time

<table>
<tr><td><b>HW address:</b></td><td><code>0x544</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x4</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_9_jesd_input_processor_second_delay_time</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.9.jesd_input_processor.second_delay_time</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Amount to delay a 1pps to align properly with frame structure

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
    <td colspan="8" align="center">second_delay_time[31:24]</td>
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
    <td colspan="8" align="center">second_delay_time[23:16]</td>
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
    <td colspan="8" align="center">second_delay_time[15:8]</td>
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
    <td colspan="8" align="center">second_delay_time[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | second_delay_time | Amount to delay a 1pps to align properly with frame structure |

### 2.130. jesd_input_channels.9.jesd_input_processor.stream_number

<table>
<tr><td><b>HW address:</b></td><td><code>0x548</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x8</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_9_jesd_input_processor_stream_number</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.9.jesd_input_processor.stream_number</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

The VITA49 Stream Number for this channel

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
    <td colspan="8" align="center">stream_number[31:24]</td>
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
    <td colspan="8" align="center">stream_number[23:16]</td>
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
    <td colspan="8" align="center">stream_number[15:8]</td>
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
    <td colspan="8" align="center">stream_number[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | stream_number | The VITA49 Stream Number for this channel |

### 2.131. jesd_input_channels.9.jesd_input_processor.epoch_sec

<table>
<tr><td><b>HW address:</b></td><td><code>0x54c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0xc</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_9_jesd_input_processor_epoch_sec</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.9.jesd_input_processor.epoch_sec</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

The VITA49 Second reference set to +1 from the current time, and then use start channel Reg to "Set the time".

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
    <td colspan="8" align="center">epoch_sec[31:24]</td>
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
    <td colspan="8" align="center">epoch_sec[23:16]</td>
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
    <td colspan="8" align="center">epoch_sec[15:8]</td>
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
    <td colspan="8" align="center">epoch_sec[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | epoch_sec | The VITA49 Second reference set to +1 from the current time, and then use start channel Reg to "Set the time". |

### 2.132. jesd_input_channels.9.jesd_input_processor.sync_sample_count

<table>
<tr><td><b>HW address:</b></td><td><code>0x550</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x10</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_9_jesd_input_processor_sync_sample_count</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.9.jesd_input_processor.sync_sample_count</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Initial Sample Count value on initial synchronization.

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
    <td colspan="8" align="center">sync_sample_count[63:56]</td>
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
    <td colspan="8" align="center">sync_sample_count[55:48]</td>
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
    <td colspan="8" align="center">sync_sample_count[47:40]</td>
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
    <td colspan="8" align="center">sync_sample_count[39:32]</td>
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
    <td colspan="8" align="center">sync_sample_count[31:24]</td>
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
    <td colspan="8" align="center">sync_sample_count[23:16]</td>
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
    <td colspan="8" align="center">sync_sample_count[15:8]</td>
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
    <td colspan="8" align="center">sync_sample_count[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 63:0 | sync_sample_count | Initial Sample Count value on initial synchronization. |

### 2.133. jesd_input_channels.9.jesd_input_processor.startchannel_reg

<table>
<tr><td><b>HW address:</b></td><td><code>0x558</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x18</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_9_jesd_input_processor_startchannel_reg</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.9.jesd_input_processor.startchannel_reg</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Fields necessary to start or end a channel and control sync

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
    <td colspan="8" align="center">delay_mux_reg[7:0]</td>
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
    <td>Enable_Input_Processor</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>-</td>
    <td>pps_sync_req</td>
    <td>channel_changing_flag</td>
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
    <td colspan="8" align="center">fpga_channel_num[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 7:0 | fpga_channel_num | Channel Number to use internally on DBE |
| 8 | channel_changing_flag | set to '1' when channel is about to change, set to '0' (and set new channel number above) when channel change complete |
| 9 | pps_sync_req | Request Synchronization to 1pps to '1' when a pps sync is request, must be set at the bottom of a sec, about 1/2 sec before 1pps is expected |
| 15 | Enable_Input_Processor | Set to '1' by software to allow channels to start |
| 31:24 | delay_mux_reg | Single cycle delays to data within framing, use to realign miss-synced ADCs, should be 0 if ADCs have delay matched SYSref lines |

### 2.134. jesd_input_channels.9.jesd_input_processor.pps_error

<table>
<tr><td><b>HW address:</b></td><td><code>0x55c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_9_jesd_input_processor_pps_error</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.9.jesd_input_processor.pps_error</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Captured typically 1pps to indicate the error on the 1pps signal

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
    <td colspan="8" align="center">pps_error[31:24]</td>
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
    <td colspan="8" align="center">pps_error[23:16]</td>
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
    <td colspan="8" align="center">pps_error[15:8]</td>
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
    <td colspan="8" align="center">pps_error[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | pps_error | Captured typically 1pps to indicate the error on the 1pps signal |

### 2.135. jesd_input_channels.9.jesd_input_processor.frame_error_cnt

<table>
<tr><td><b>HW address:</b></td><td><code>0x560</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x20</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_9_jesd_input_processor_frame_error_cnt</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.9.jesd_input_processor.frame_error_cnt</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Indicates the number of Frame Errors that have occured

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
    <td colspan="8" align="center">frame_error_cnt[31:24]</td>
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
    <td colspan="8" align="center">frame_error_cnt[23:16]</td>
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
    <td colspan="8" align="center">frame_error_cnt[15:8]</td>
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
    <td colspan="8" align="center">frame_error_cnt[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | frame_error_cnt | Indicates the number of Frame Errors that have occured |

### 2.136. jesd_input_channels.9.jesd_input_processor.multi_frames_counter

<table>
<tr><td><b>HW address:</b></td><td><code>0x564</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x24</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_9_jesd_input_processor_multi_frames_counter</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.9.jesd_input_processor.multi_frames_counter</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Indicates the number of multiframes processed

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
    <td colspan="8" align="center">multi_frames_counter[31:24]</td>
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
    <td colspan="8" align="center">multi_frames_counter[23:16]</td>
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
    <td colspan="8" align="center">multi_frames_counter[15:8]</td>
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
    <td colspan="8" align="center">multi_frames_counter[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | multi_frames_counter | Indicates the number of multiframes processed |

### 2.137. jesd_input_channels.9.jesd_input_processor.j204_Errors

<table>
<tr><td><b>HW address:</b></td><td><code>0x568</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x28</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_9_jesd_input_processor_j204_Errors</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.9.jesd_input_processor.j204_Errors</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Error Flags and status monitors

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
    <td>meta_fifo_ovf</td>
    <td>channe_to_channel_frame_error</td>
    <td>frame_to_long_error</td>
    <td>pps_error_flag</td>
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
    <td colspan="8" align="center">pps_arrival_frame[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 7:0 | pps_arrival_frame | Tuning indicator for pps delay, should always be between 6-10 in normal operation |
| 16 | pps_error_flag | Indicates an Error has occured on 1pps |
| 17 | frame_to_long_error | Indicates a JESD Framining error has occurred |
| 18 | channe_to_channel_frame_error | Indicates the JESD Pre AXI FIFO Overflow has occurred |
| 19 | meta_fifo_ovf | Indicates the Packet Meta fifo has overflown |

### 2.138. jesd_input_channels.9.jesd_input_processor.axi_buffer_errors

<table>
<tr><td><b>HW address:</b></td><td><code>0x56c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x2c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>jesd_input_channels_9_jesd_input_processor_axi_buffer_errors</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>jesd_input_channels.9.jesd_input_processor.axi_buffer_errors</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Captured typically 1pps to indicate the error on the 1pps signal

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
    <td>width_adapt_datafifo_overflow</td>
    <td>width_adapt_datafifo_underflow</td>
    <td>width_out_fifo_ovf</td>
    <td>width_adapt_error</td>
    <td>predata_fifo_uf</td>
    <td>predata_fifo_ovf</td>
    <td>preout_fifo_ovf</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | preout_fifo_ovf | Indicates a width adaption error |
| 1 | predata_fifo_ovf | Indicates a preout fifo overflow |
| 2 | predata_fifo_uf | Indicates a pre-data fifo underflow |
| 3 | width_adapt_error | Width adapter output fifo overflow |
| 4 | width_out_fifo_ovf | Width adapter data fifo underflow |
| 5 | width_adapt_datafifo_underflow | Width adapter data fifo overflow |
| 6 | width_adapt_datafifo_overflow | AXIS output meta fifo overflow |

