# dbe_proto_top_eth

Intel F-Tile IP

## 1. Memory map summary

| HW address | Type | Name | Description |
| --- | --- | --- | --- |
| `0x00000-0x0ffff` | SUBMAP | eth_mac_0_regs | Register map for the existing Intel F-Tile 400G Ethernet MAC 0 Registers |
| `0x00100` | REG | [eth_mac_0_regs.gui_options](#21-eth_mac_0_regsgui_options) | IP config as specified in Quartus |
| `0x00104` | REG | [eth_mac_0_regs.qhip_scratch](#22-eth_mac_0_regsqhip_scratch) | scratch register |
| `0x00108` | REG | [eth_mac_0_regs.soft_reset_ctrl](#23-eth_mac_0_regssoft_reset_ctrl) | Soft resets |
| `0x0010c` | REG | [eth_mac_0_regs.reset_status](#24-eth_mac_0_regsreset_status) | Reset Status |
| `0x00110` | REG | [eth_mac_0_regs.phy_tx_pll_locked](#25-eth_mac_0_regsphy_tx_pll_locked) | TX PLL Locked Status |
| `0x00114` | REG | [eth_mac_0_regs.phy_rx_cdr_pll_locked](#26-eth_mac_0_regsphy_rx_cdr_pll_locked) | RX CDR PLL Locked Status |
| `0x00118` | REG | [eth_mac_0_regs.pcs_status](#27-eth_mac_0_regspcs_status) | PCS Status |
| `0x01000` | REG | [eth_mac_0_regs.config_ctrl](#28-eth_mac_0_regsconfig_ctrl) | Configures control register |
| `0x01228` | REG | [eth_mac_0_regs.rxmac_ehip_cfg](#29-eth_mac_0_regsrxmac_ehip_cfg) | Configures EHIP specific RX MAC features |
| `0x01274` | REG | [eth_mac_0_regs.cntr_tx_config](#210-eth_mac_0_regscntr_tx_config) | Configures bits to control behavior of the TX stats counters |
| `0x01278` | REG | [eth_mac_0_regs.cntr_rx_config](#211-eth_mac_0_regscntr_rx_config) | Configures bits to control behavior of the RX stats counters |
| `0x01800` | REG | [eth_mac_0_regs.cntr_tx_fragments_lo](#212-eth_mac_0_regscntr_tx_fragments_lo) | Least significant 32 bits of counter for TX frames less than 64 bytes |
| `0x01804` | REG | [eth_mac_0_regs.cntr_tx_fragments_hi](#213-eth_mac_0_regscntr_tx_fragments_hi) | Most significant 32 bits of counter for TX frames less than 64 bytes |
| `0x01808` | REG | [eth_mac_0_regs.cntr_tx_jabbers_lo](#214-eth_mac_0_regscntr_tx_jabbers_lo) | Least significant 32 bits of counter for TX frames over MTU size |
| `0x0180c` | REG | [eth_mac_0_regs.cntr_tx_jabbers_hi](#215-eth_mac_0_regscntr_tx_jabbers_hi) | Most significant 32 bits of counter for TX frames over MTU size |
| `0x01858` | REG | [eth_mac_0_regs.cntr_tx_64b_lo](#216-eth_mac_0_regscntr_tx_64b_lo) | Least significant 32 bits of counter for TX frames of 64-bytes |
| `0x0185c` | REG | [eth_mac_0_regs.cntr_tx_64b_hi](#217-eth_mac_0_regscntr_tx_64b_hi) | Most significant 32 bits of counter for TX frames of 64-bytes |
| `0x01860` | REG | [eth_mac_0_regs.cntr_tx_65b_to_127b_lo](#218-eth_mac_0_regscntr_tx_65b_to_127b_lo) | Least significant 32 bits of counter for TX frames of 65-bytes to 127-bytes |
| `0x01864` | REG | [eth_mac_0_regs.cntr_tx_65b_to_127b_hi](#219-eth_mac_0_regscntr_tx_65b_to_127b_hi) | Most significant 32 bits of counter for TX frames of 65-bytes to 127-bytes |
| `0x01868` | REG | [eth_mac_0_regs.cntr_tx_128b_to_255b_lo](#220-eth_mac_0_regscntr_tx_128b_to_255b_lo) | Least significant 32 bits of counter for TX frames of 128-bytes to 255-bytes |
| `0x0186c` | REG | [eth_mac_0_regs.cntr_tx_128b_to_255b_hi](#221-eth_mac_0_regscntr_tx_128b_to_255b_hi) | Most significant 32 bits of counter for TX frames of 128-bytes to 255-bytes |
| `0x01870` | REG | [eth_mac_0_regs.cntr_tx_256b_to_511b_lo](#222-eth_mac_0_regscntr_tx_256b_to_511b_lo) | Least significant 32 bits of counter for TX frames of 256-bytes to 511-bytes |
| `0x01874` | REG | [eth_mac_0_regs.cntr_tx_256b_to_511b_hi](#223-eth_mac_0_regscntr_tx_256b_to_511b_hi) | Most significant 32 bits of counter for TX frames of 256-bytes to 511-bytes |
| `0x01878` | REG | [eth_mac_0_regs.cntr_tx_512b_to_1023b_lo](#224-eth_mac_0_regscntr_tx_512b_to_1023b_lo) | Least significant 32 bits of counter for TX frames of 512-bytes to 1023-bytes |
| `0x0187c` | REG | [eth_mac_0_regs.cntr_tx_512b_to_1023b_hi](#225-eth_mac_0_regscntr_tx_512b_to_1023b_hi) | Most significant 32 bits of counter for TX frames of 512-bytes to 1023-bytes |
| `0x01880` | REG | [eth_mac_0_regs.cntr_tx_1024b_to_1518b_lo](#226-eth_mac_0_regscntr_tx_1024b_to_1518b_lo) | Least significant 32 bits of counter for TX frames of 1024-bytes to 1518-bytes |
| `0x01884` | REG | [eth_mac_0_regs.cntr_tx_1024b_to_1518b_hi](#227-eth_mac_0_regscntr_tx_1024b_to_1518b_hi) | Most significant 32 bits of counter for TX frames of 1024-bytes to 1518-bytes |
| `0x01888` | REG | [eth_mac_0_regs.cntr_tx_1519b_to_maxb_lo](#228-eth_mac_0_regscntr_tx_1519b_to_maxb_lo) | Least significant 32 bits of counter for TX frames of 1519-bytes to max-bytes |
| `0x0188c` | REG | [eth_mac_0_regs.cntr_tx_1519b_to_maxb_hi](#229-eth_mac_0_regscntr_tx_1519b_to_maxb_hi) | Most significant 32 bits of counter for TX frames of 1519-bytes to max-bytes |
| `0x01910` | REG | [eth_mac_0_regs.cntr_tx_dropped_lo](#230-eth_mac_0_regscntr_tx_dropped_lo) | Least significant 32 bits of counter for TX frames dropped due to errors |
| `0x01914` | REG | [eth_mac_0_regs.cntr_tx_dropped_hi](#231-eth_mac_0_regscntr_tx_dropped_hi) | Most significant 32 bits of counter for TX frames dropped due to errors |
| `0x01934` | REG | [eth_mac_0_regs.cntr_rx_fragments_lo](#232-eth_mac_0_regscntr_rx_fragments_lo) | Least significant 32 bits of counter for RX frames less than 64 bytes |
| `0x01938` | REG | [eth_mac_0_regs.cntr_rx_fragments_hi](#233-eth_mac_0_regscntr_rx_fragments_hi) | Most significant 32 bits of counter for RX frames less than 64 bytes |
| `0x0193c` | REG | [eth_mac_0_regs.cntr_rx_jabbers_lo](#234-eth_mac_0_regscntr_rx_jabbers_lo) | Least significant 32 bits of counter for RX frames over MTU size |
| `0x01940` | REG | [eth_mac_0_regs.cntr_rx_jabbers_hi](#235-eth_mac_0_regscntr_rx_jabbers_hi) | Most significant 32 bits of counter for RX frames over MTU size |
| `0x0194c` | REG | [eth_mac_0_regs.cntr_rx_fcs_errs_lo](#236-eth_mac_0_regscntr_rx_fcs_errs_lo) | Least significant 32 bits of counter for RX frames with invalid FCS |
| `0x01950` | REG | [eth_mac_0_regs.cntr_rx_fcs_errs_hi](#237-eth_mac_0_regscntr_rx_fcs_errs_hi) | Most significant 32 bits of counter for RX frames with invalid FCS |
| `0x0198c` | REG | [eth_mac_0_regs.cntr_rx_64b_lo](#238-eth_mac_0_regscntr_rx_64b_lo) | Least significant 32 bits of counter for RX frames of 64-bytes |
| `0x01990` | REG | [eth_mac_0_regs.cntr_rx_64b_hi](#239-eth_mac_0_regscntr_rx_64b_hi) | Most significant 32 bits of counter for RX frames of 64-bytes |
| `0x01994` | REG | [eth_mac_0_regs.cntr_rx_65b_to_127b_lo](#240-eth_mac_0_regscntr_rx_65b_to_127b_lo) | Least significant 32 bits of counter for RX frames of 65-bytes to 127-bytes |
| `0x01998` | REG | [eth_mac_0_regs.cntr_rx_65b_to_127b_hi](#241-eth_mac_0_regscntr_rx_65b_to_127b_hi) | Most significant 32 bits of counter for RX frames of 65-bytes to 127-bytes |
| `0x0199c` | REG | [eth_mac_0_regs.cntr_rx_128b_to_255b_lo](#242-eth_mac_0_regscntr_rx_128b_to_255b_lo) | Least significant 32 bits of counter for RX frames of 128-bytes to 255-bytes |
| `0x019a0` | REG | [eth_mac_0_regs.cntr_rx_128b_to_255b_hi](#243-eth_mac_0_regscntr_rx_128b_to_255b_hi) | Most significant 32 bits of counter for RX frames of 128-bytes to 255-bytes |
| `0x019a4` | REG | [eth_mac_0_regs.cntr_rx_256b_to_511b_lo](#244-eth_mac_0_regscntr_rx_256b_to_511b_lo) | Least significant 32 bits of counter for RX frames of 256-bytes to 511-bytes |
| `0x019a8` | REG | [eth_mac_0_regs.cntr_rx_256b_to_511b_hi](#245-eth_mac_0_regscntr_rx_256b_to_511b_hi) | Most significant 32 bits of counter for RX frames of 256-bytes to 511-bytes |
| `0x019ac` | REG | [eth_mac_0_regs.cntr_rx_512b_to_1023b_lo](#246-eth_mac_0_regscntr_rx_512b_to_1023b_lo) | Least significant 32 bits of counter for RX frames of 512-bytes to 1023-bytes |
| `0x019b0` | REG | [eth_mac_0_regs.cntr_rx_512b_to_1023b_hi](#247-eth_mac_0_regscntr_rx_512b_to_1023b_hi) | Most significant 32 bits of counter for RX frames of 512-bytes to 1023-bytes |
| `0x019b4` | REG | [eth_mac_0_regs.cntr_rx_1024b_to_1518b_lo](#248-eth_mac_0_regscntr_rx_1024b_to_1518b_lo) | Least significant 32 bits of counter for RX frames of 1024-bytes to 1518-bytes |
| `0x019b8` | REG | [eth_mac_0_regs.cntr_rx_1024b_to_1518b_hi](#249-eth_mac_0_regscntr_rx_1024b_to_1518b_hi) | Most significant 32 bits of counter for RX frames of 1024-bytes to 1518-bytes |
| `0x019bc` | REG | [eth_mac_0_regs.cntr_rx_1519b_to_maxb_lo](#250-eth_mac_0_regscntr_rx_1519b_to_maxb_lo) | Least significant 32 bits of counter for RX frames of 1519-bytes to max-bytes |
| `0x019c0` | REG | [eth_mac_0_regs.cntr_rx_1519b_to_maxb_hi](#251-eth_mac_0_regscntr_rx_1519b_to_maxb_hi) | Most significant 32 bits of counter for RX frames of 1519-bytes to max-bytes |
| `0x01a44` | REG | [eth_mac_0_regs.cntr_rx_dropped_lo](#252-eth_mac_0_regscntr_rx_dropped_lo) | Least significant 32 bits of counter for RX frames dropped due to errors |
| `0x01a48` | REG | [eth_mac_0_regs.cntr_rx_dropped_hi](#253-eth_mac_0_regscntr_rx_dropped_hi) | Most significant 32 bits of counter for RX frames dropped due to errors |
| `0x06070` | REG | [eth_mac_0_regs.xcvr_lbpk](#254-eth_mac_0_regsxcvr_lbpk) | Sets loopback for the XCVR lane |
| `0x10000-0x1ffff` | SUBMAP | eth_mac_1_regs | Register map for the existing Intel F-Tile 400G Ethernet MAC 1 Registers |
| `0x10100` | REG | [eth_mac_1_regs.gui_options](#255-eth_mac_1_regsgui_options) | IP config as specified in Quartus |
| `0x10104` | REG | [eth_mac_1_regs.qhip_scratch](#256-eth_mac_1_regsqhip_scratch) | scratch register |
| `0x10108` | REG | [eth_mac_1_regs.soft_reset_ctrl](#257-eth_mac_1_regssoft_reset_ctrl) | Soft resets |
| `0x1010c` | REG | [eth_mac_1_regs.reset_status](#258-eth_mac_1_regsreset_status) | Reset Status |
| `0x10110` | REG | [eth_mac_1_regs.phy_tx_pll_locked](#259-eth_mac_1_regsphy_tx_pll_locked) | TX PLL Locked Status |
| `0x10114` | REG | [eth_mac_1_regs.phy_rx_cdr_pll_locked](#260-eth_mac_1_regsphy_rx_cdr_pll_locked) | RX CDR PLL Locked Status |
| `0x10118` | REG | [eth_mac_1_regs.pcs_status](#261-eth_mac_1_regspcs_status) | PCS Status |
| `0x11000` | REG | [eth_mac_1_regs.config_ctrl](#262-eth_mac_1_regsconfig_ctrl) | Configures control register |
| `0x11228` | REG | [eth_mac_1_regs.rxmac_ehip_cfg](#263-eth_mac_1_regsrxmac_ehip_cfg) | Configures EHIP specific RX MAC features |
| `0x11274` | REG | [eth_mac_1_regs.cntr_tx_config](#264-eth_mac_1_regscntr_tx_config) | Configures bits to control behavior of the TX stats counters |
| `0x11278` | REG | [eth_mac_1_regs.cntr_rx_config](#265-eth_mac_1_regscntr_rx_config) | Configures bits to control behavior of the RX stats counters |
| `0x11800` | REG | [eth_mac_1_regs.cntr_tx_fragments_lo](#266-eth_mac_1_regscntr_tx_fragments_lo) | Least significant 32 bits of counter for TX frames less than 64 bytes |
| `0x11804` | REG | [eth_mac_1_regs.cntr_tx_fragments_hi](#267-eth_mac_1_regscntr_tx_fragments_hi) | Most significant 32 bits of counter for TX frames less than 64 bytes |
| `0x11808` | REG | [eth_mac_1_regs.cntr_tx_jabbers_lo](#268-eth_mac_1_regscntr_tx_jabbers_lo) | Least significant 32 bits of counter for TX frames over MTU size |
| `0x1180c` | REG | [eth_mac_1_regs.cntr_tx_jabbers_hi](#269-eth_mac_1_regscntr_tx_jabbers_hi) | Most significant 32 bits of counter for TX frames over MTU size |
| `0x11858` | REG | [eth_mac_1_regs.cntr_tx_64b_lo](#270-eth_mac_1_regscntr_tx_64b_lo) | Least significant 32 bits of counter for TX frames of 64-bytes |
| `0x1185c` | REG | [eth_mac_1_regs.cntr_tx_64b_hi](#271-eth_mac_1_regscntr_tx_64b_hi) | Most significant 32 bits of counter for TX frames of 64-bytes |
| `0x11860` | REG | [eth_mac_1_regs.cntr_tx_65b_to_127b_lo](#272-eth_mac_1_regscntr_tx_65b_to_127b_lo) | Least significant 32 bits of counter for TX frames of 65-bytes to 127-bytes |
| `0x11864` | REG | [eth_mac_1_regs.cntr_tx_65b_to_127b_hi](#273-eth_mac_1_regscntr_tx_65b_to_127b_hi) | Most significant 32 bits of counter for TX frames of 65-bytes to 127-bytes |
| `0x11868` | REG | [eth_mac_1_regs.cntr_tx_128b_to_255b_lo](#274-eth_mac_1_regscntr_tx_128b_to_255b_lo) | Least significant 32 bits of counter for TX frames of 128-bytes to 255-bytes |
| `0x1186c` | REG | [eth_mac_1_regs.cntr_tx_128b_to_255b_hi](#275-eth_mac_1_regscntr_tx_128b_to_255b_hi) | Most significant 32 bits of counter for TX frames of 128-bytes to 255-bytes |
| `0x11870` | REG | [eth_mac_1_regs.cntr_tx_256b_to_511b_lo](#276-eth_mac_1_regscntr_tx_256b_to_511b_lo) | Least significant 32 bits of counter for TX frames of 256-bytes to 511-bytes |
| `0x11874` | REG | [eth_mac_1_regs.cntr_tx_256b_to_511b_hi](#277-eth_mac_1_regscntr_tx_256b_to_511b_hi) | Most significant 32 bits of counter for TX frames of 256-bytes to 511-bytes |
| `0x11878` | REG | [eth_mac_1_regs.cntr_tx_512b_to_1023b_lo](#278-eth_mac_1_regscntr_tx_512b_to_1023b_lo) | Least significant 32 bits of counter for TX frames of 512-bytes to 1023-bytes |
| `0x1187c` | REG | [eth_mac_1_regs.cntr_tx_512b_to_1023b_hi](#279-eth_mac_1_regscntr_tx_512b_to_1023b_hi) | Most significant 32 bits of counter for TX frames of 512-bytes to 1023-bytes |
| `0x11880` | REG | [eth_mac_1_regs.cntr_tx_1024b_to_1518b_lo](#280-eth_mac_1_regscntr_tx_1024b_to_1518b_lo) | Least significant 32 bits of counter for TX frames of 1024-bytes to 1518-bytes |
| `0x11884` | REG | [eth_mac_1_regs.cntr_tx_1024b_to_1518b_hi](#281-eth_mac_1_regscntr_tx_1024b_to_1518b_hi) | Most significant 32 bits of counter for TX frames of 1024-bytes to 1518-bytes |
| `0x11888` | REG | [eth_mac_1_regs.cntr_tx_1519b_to_maxb_lo](#282-eth_mac_1_regscntr_tx_1519b_to_maxb_lo) | Least significant 32 bits of counter for TX frames of 1519-bytes to max-bytes |
| `0x1188c` | REG | [eth_mac_1_regs.cntr_tx_1519b_to_maxb_hi](#283-eth_mac_1_regscntr_tx_1519b_to_maxb_hi) | Most significant 32 bits of counter for TX frames of 1519-bytes to max-bytes |
| `0x11910` | REG | [eth_mac_1_regs.cntr_tx_dropped_lo](#284-eth_mac_1_regscntr_tx_dropped_lo) | Least significant 32 bits of counter for TX frames dropped due to errors |
| `0x11914` | REG | [eth_mac_1_regs.cntr_tx_dropped_hi](#285-eth_mac_1_regscntr_tx_dropped_hi) | Most significant 32 bits of counter for TX frames dropped due to errors |
| `0x11934` | REG | [eth_mac_1_regs.cntr_rx_fragments_lo](#286-eth_mac_1_regscntr_rx_fragments_lo) | Least significant 32 bits of counter for RX frames less than 64 bytes |
| `0x11938` | REG | [eth_mac_1_regs.cntr_rx_fragments_hi](#287-eth_mac_1_regscntr_rx_fragments_hi) | Most significant 32 bits of counter for RX frames less than 64 bytes |
| `0x1193c` | REG | [eth_mac_1_regs.cntr_rx_jabbers_lo](#288-eth_mac_1_regscntr_rx_jabbers_lo) | Least significant 32 bits of counter for RX frames over MTU size |
| `0x11940` | REG | [eth_mac_1_regs.cntr_rx_jabbers_hi](#289-eth_mac_1_regscntr_rx_jabbers_hi) | Most significant 32 bits of counter for RX frames over MTU size |
| `0x1194c` | REG | [eth_mac_1_regs.cntr_rx_fcs_errs_lo](#290-eth_mac_1_regscntr_rx_fcs_errs_lo) | Least significant 32 bits of counter for RX frames with invalid FCS |
| `0x11950` | REG | [eth_mac_1_regs.cntr_rx_fcs_errs_hi](#291-eth_mac_1_regscntr_rx_fcs_errs_hi) | Most significant 32 bits of counter for RX frames with invalid FCS |
| `0x1198c` | REG | [eth_mac_1_regs.cntr_rx_64b_lo](#292-eth_mac_1_regscntr_rx_64b_lo) | Least significant 32 bits of counter for RX frames of 64-bytes |
| `0x11990` | REG | [eth_mac_1_regs.cntr_rx_64b_hi](#293-eth_mac_1_regscntr_rx_64b_hi) | Most significant 32 bits of counter for RX frames of 64-bytes |
| `0x11994` | REG | [eth_mac_1_regs.cntr_rx_65b_to_127b_lo](#294-eth_mac_1_regscntr_rx_65b_to_127b_lo) | Least significant 32 bits of counter for RX frames of 65-bytes to 127-bytes |
| `0x11998` | REG | [eth_mac_1_regs.cntr_rx_65b_to_127b_hi](#295-eth_mac_1_regscntr_rx_65b_to_127b_hi) | Most significant 32 bits of counter for RX frames of 65-bytes to 127-bytes |
| `0x1199c` | REG | [eth_mac_1_regs.cntr_rx_128b_to_255b_lo](#296-eth_mac_1_regscntr_rx_128b_to_255b_lo) | Least significant 32 bits of counter for RX frames of 128-bytes to 255-bytes |
| `0x119a0` | REG | [eth_mac_1_regs.cntr_rx_128b_to_255b_hi](#297-eth_mac_1_regscntr_rx_128b_to_255b_hi) | Most significant 32 bits of counter for RX frames of 128-bytes to 255-bytes |
| `0x119a4` | REG | [eth_mac_1_regs.cntr_rx_256b_to_511b_lo](#298-eth_mac_1_regscntr_rx_256b_to_511b_lo) | Least significant 32 bits of counter for RX frames of 256-bytes to 511-bytes |
| `0x119a8` | REG | [eth_mac_1_regs.cntr_rx_256b_to_511b_hi](#299-eth_mac_1_regscntr_rx_256b_to_511b_hi) | Most significant 32 bits of counter for RX frames of 256-bytes to 511-bytes |
| `0x119ac` | REG | [eth_mac_1_regs.cntr_rx_512b_to_1023b_lo](#2100-eth_mac_1_regscntr_rx_512b_to_1023b_lo) | Least significant 32 bits of counter for RX frames of 512-bytes to 1023-bytes |
| `0x119b0` | REG | [eth_mac_1_regs.cntr_rx_512b_to_1023b_hi](#2101-eth_mac_1_regscntr_rx_512b_to_1023b_hi) | Most significant 32 bits of counter for RX frames of 512-bytes to 1023-bytes |
| `0x119b4` | REG | [eth_mac_1_regs.cntr_rx_1024b_to_1518b_lo](#2102-eth_mac_1_regscntr_rx_1024b_to_1518b_lo) | Least significant 32 bits of counter for RX frames of 1024-bytes to 1518-bytes |
| `0x119b8` | REG | [eth_mac_1_regs.cntr_rx_1024b_to_1518b_hi](#2103-eth_mac_1_regscntr_rx_1024b_to_1518b_hi) | Most significant 32 bits of counter for RX frames of 1024-bytes to 1518-bytes |
| `0x119bc` | REG | [eth_mac_1_regs.cntr_rx_1519b_to_maxb_lo](#2104-eth_mac_1_regscntr_rx_1519b_to_maxb_lo) | Least significant 32 bits of counter for RX frames of 1519-bytes to max-bytes |
| `0x119c0` | REG | [eth_mac_1_regs.cntr_rx_1519b_to_maxb_hi](#2105-eth_mac_1_regscntr_rx_1519b_to_maxb_hi) | Most significant 32 bits of counter for RX frames of 1519-bytes to max-bytes |
| `0x11a44` | REG | [eth_mac_1_regs.cntr_rx_dropped_lo](#2106-eth_mac_1_regscntr_rx_dropped_lo) | Least significant 32 bits of counter for RX frames dropped due to errors |
| `0x11a48` | REG | [eth_mac_1_regs.cntr_rx_dropped_hi](#2107-eth_mac_1_regscntr_rx_dropped_hi) | Most significant 32 bits of counter for RX frames dropped due to errors |
| `0x16070` | REG | [eth_mac_1_regs.xcvr_lbpk](#2108-eth_mac_1_regsxcvr_lbpk) | Sets loopback for the XCVR lane |
| `0x20000-0x2ffff` | SUBMAP | eth_xcvr_n_regs | Register map for the Intel F-Tile XCVR N Registers |
| `0x2003c` | REG | [eth_xcvr_n_regs.xcvr_link_test_ctrl](#2109-eth_xcvr_n_regsxcvr_link_test_ctrl) | XCVR link test reg (upperAddr:0x9) |
| `0x20040` | REG | [eth_xcvr_n_regs.xcvr_phy_test_ctrl](#2110-eth_xcvr_n_regsxcvr_phy_test_ctrl) | XCVR phy test reg (upperAddr:0x9) |
| `0x2fffc` | REG | [eth_xcvr_n_regs.cfg_lane_number](#2111-eth_xcvr_n_regscfg_lane_number) | Lane identifiers for the XCVR (upperAddr:0xF) |
| `0x30000-0x3001f` | SUBMAP | eth_mac_0_ip_adapter | Regs for the eth_mac_ip_adapter for Ethernet MAC 0 |
| `0x30000-0x30007` | SUBMAP | eth_mac_0_ip_adapter.ip_resets | bit 0 = reconfig reset; bit 1 = global IP reset; bit 2 = tx reset; bit3 = rx reset; bit4 = main reset for clock domain... |
| `0x30000` | REG | [eth_mac_0_ip_adapter.ip_resets.ResetControl](#2112-eth_mac_0_ip_adapterip_resetsresetcontrol) | Controls Reset for a Reset Domain.  Each bit indicates a different staged reset domain |
| `0x30004` | REG | [eth_mac_0_ip_adapter.ip_resets.ResetStatus](#2113-eth_mac_0_ip_adapterip_resetsresetstatus) | Indicates the current Status of Reset |
| `0x30008` | REG | [eth_mac_0_ip_adapter.ip_reset_acks](#2114-eth_mac_0_ip_adapterip_reset_acks) | IP reset ACK_Ns (reset must remain asserted until ACK'd here with 0) |
| `0x3000c` | REG | [eth_mac_0_ip_adapter.ip_tx_stats](#2115-eth_mac_0_ip_adapterip_tx_stats) | TX stats from IP necessary to ensure clean IP boot-up |
| `0x30010` | REG | [eth_mac_0_ip_adapter.ip_rx_stats](#2116-eth_mac_0_ip_adapterip_rx_stats) | RX stats from IP necessary to ensure clean IP boot-up |
| `0x30014` | REG | [eth_mac_0_ip_adapter.data_path_ctrl](#2117-eth_mac_0_ip_adapterdata_path_ctrl) | Control reg for interface to/from Ethernet MAC |
| `0x30018` | REG | [eth_mac_0_ip_adapter.avl_bus_ctrl](#2118-eth_mac_0_ip_adapteravl_bus_ctrl) | Control reg for Avalon bus to/from Ethernet MAC |
| `0x3001c` | REG | [eth_mac_0_ip_adapter.xcvr_regs_ctrl](#2119-eth_mac_0_ip_adapterxcvr_regs_ctrl) | Control over AXI bus connected to the XCVR register interfaces |
| `0x30020-0x3003f` | SUBMAP | eth_mac_1_ip_adapter | Regs for the eth_mac_ip_adapter for Ethernet MAC 1 |
| `0x30020-0x30027` | SUBMAP | eth_mac_1_ip_adapter.ip_resets | bit 0 = reconfig reset; bit 1 = global IP reset; bit 2 = tx reset; bit3 = rx reset; bit4 = main reset for clock domain... |
| `0x30020` | REG | [eth_mac_1_ip_adapter.ip_resets.ResetControl](#2120-eth_mac_1_ip_adapterip_resetsresetcontrol) | Controls Reset for a Reset Domain.  Each bit indicates a different staged reset domain |
| `0x30024` | REG | [eth_mac_1_ip_adapter.ip_resets.ResetStatus](#2121-eth_mac_1_ip_adapterip_resetsresetstatus) | Indicates the current Status of Reset |
| `0x30028` | REG | [eth_mac_1_ip_adapter.ip_reset_acks](#2122-eth_mac_1_ip_adapterip_reset_acks) | IP reset ACK_Ns (reset must remain asserted until ACK'd here with 0) |
| `0x3002c` | REG | [eth_mac_1_ip_adapter.ip_tx_stats](#2123-eth_mac_1_ip_adapterip_tx_stats) | TX stats from IP necessary to ensure clean IP boot-up |
| `0x30030` | REG | [eth_mac_1_ip_adapter.ip_rx_stats](#2124-eth_mac_1_ip_adapterip_rx_stats) | RX stats from IP necessary to ensure clean IP boot-up |
| `0x30034` | REG | [eth_mac_1_ip_adapter.data_path_ctrl](#2125-eth_mac_1_ip_adapterdata_path_ctrl) | Control reg for interface to/from Ethernet MAC |
| `0x30038` | REG | [eth_mac_1_ip_adapter.avl_bus_ctrl](#2126-eth_mac_1_ip_adapteravl_bus_ctrl) | Control reg for Avalon bus to/from Ethernet MAC |
| `0x3003c` | REG | [eth_mac_1_ip_adapter.xcvr_regs_ctrl](#2127-eth_mac_1_ip_adapterxcvr_regs_ctrl) | Control over AXI bus connected to the XCVR register interfaces |

## 2. Register description

### 2.1. eth_mac_0_regs.gui_options

<table>
<tr><td><b>HW address:</b></td><td><code>0x100</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x100</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_gui_options</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.gui_options</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

IP config as specified in Quartus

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
    <td>num_lanes[3:3]</td>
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
    <td colspan="3" align="center">num_lanes[2:0]</td>
    <td>xcvr_type</td>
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
    <td>modulation_type</td>
    <td>anlt_enable</td>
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
    <td colspan="3" align="center">eth_rate[2:0]</td>
    <td colspan="3" align="center">tile_name[2:0]</td>
    <td colspan="2" align="center">device_name[1:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 1:0 | device_name | 0 - Reserved; 1 - Intel Agilex |
| 4:2 | tile_name | 0...2 - Reserved; 3 - F-Tile; 4...7 - Reserved |
| 7:5 | eth_rate | 0 - 10G; 1 - 25G; 2 - 40G; 3 - 50G; 4 - 100G; 5 - 200G; 6 - 400G; 7 - Reserved |
| 8 | anlt_enable | 0 - disabled; 1 - enabled |
| 9 | modulation_type | 0 - NRS; 1 - PAM-4 |
| 20 | xcvr_type | 0 - FGT; 1 - FHT |
| 24:21 | num_lanes | number of lanes |

### 2.2. eth_mac_0_regs.qhip_scratch

<table>
<tr><td><b>HW address:</b></td><td><code>0x104</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x104</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_qhip_scratch</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.qhip_scratch</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

scratch register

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
    <td colspan="8" align="center">qhip_scratch[31:24]</td>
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
    <td colspan="8" align="center">qhip_scratch[23:16]</td>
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
    <td colspan="8" align="center">qhip_scratch[15:8]</td>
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
    <td colspan="8" align="center">qhip_scratch[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | qhip_scratch | scratch register |

### 2.3. eth_mac_0_regs.soft_reset_ctrl

<table>
<tr><td><b>HW address:</b></td><td><code>0x108</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x108</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_soft_reset_ctrl</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.soft_reset_ctrl</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Soft resets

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
    <td>rx_rst</td>
    <td>tx_rst</td>
    <td>eio_sys_rst</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | eio_sys_rst | 1 - soft global reset (datapath and all CSR registers) |
| 1 | tx_rst | 1 - soft tx datapath reset |
| 2 | rx_rst | 1 - soft rx datapath reset |

### 2.4. eth_mac_0_regs.reset_status

<table>
<tr><td><b>HW address:</b></td><td><code>0x10c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x10c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_reset_status</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.reset_status</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Reset Status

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
| 0 | rst_ack_n | 1 - ACK that reset completed |
| 1 | tx_rst_ack_n | 1 - ACK that reset completed |
| 2 | rx_rst_ack_n | 1 - ACK that reset completed |

### 2.5. eth_mac_0_regs.phy_tx_pll_locked

<table>
<tr><td><b>HW address:</b></td><td><code>0x110</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x110</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_phy_tx_pll_locked</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.phy_tx_pll_locked</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

TX PLL Locked Status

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
    <td colspan="8" align="center">tx_pll_locked[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 7:0 | tx_pll_locked | one TX PLL per physical lane; 1 - PLL is locked |

### 2.6. eth_mac_0_regs.phy_rx_cdr_pll_locked

<table>
<tr><td><b>HW address:</b></td><td><code>0x114</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x114</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_phy_rx_cdr_pll_locked</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.phy_rx_cdr_pll_locked</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

RX CDR PLL Locked Status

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
    <td colspan="8" align="center">rx_cdr_pll_locked[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 7:0 | rx_cdr_pll_locked | one RX CDR PLL per physical lane; 1 - PLL is locked |

### 2.7. eth_mac_0_regs.pcs_status

<table>
<tr><td><b>HW address:</b></td><td><code>0x118</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x118</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_pcs_status</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.pcs_status</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

PCS Status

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
    <td>rx_pcs_ready</td>
    <td>tx_lanes_stable</td>
    <td>-</td>
    <td>deskew_status</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | deskew_status | 0 - RX EMIB not currently deskewed; 1 - RX EMIB is deskewed |
| 2 | tx_lanes_stable | 1 - TX datapath is ready |
| 3 | rx_pcs_ready | 3 - RX datapath is ready |

### 2.8. eth_mac_0_regs.config_ctrl

<table>
<tr><td><b>HW address:</b></td><td><code>0x1000</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1000</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_config_ctrl</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.config_ctrl</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Configures control register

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
    <td>rx_shadow_req</td>
    <td>tx_shadow_req</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | tx_shadow_req | 0 - Normal operations; 1 - Freeze all TX stats (resets internal counters) |
| 1 | rx_shadow_req | 0 - Normal operations; 1 - Freeze all RX stats (resets internal counters) |

### 2.9. eth_mac_0_regs.rxmac_ehip_cfg

<table>
<tr><td><b>HW address:</b></td><td><code>0x1228</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1228</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_rxmac_ehip_cfg</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.rxmac_ehip_cfg</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Configures EHIP specific RX MAC features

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
    <td colspan="2" align="center">mac_lb_mode[1:0]</td>
    <td>-</td>
    <td>-</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 3:2 | mac_lb_mode | 0 - Normal operations; 1 - Near End Loopback (MAC TX to MAC RX); put MAC into reset to change |

### 2.10. eth_mac_0_regs.cntr_tx_config

<table>
<tr><td><b>HW address:</b></td><td><code>0x1274</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1274</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_tx_config</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_tx_config</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Configures bits to control behavior of the TX stats counters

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
    <td>rst_tx_stats</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | rst_tx_stats | 1 - Reset all TX stats counters |

### 2.11. eth_mac_0_regs.cntr_rx_config

<table>
<tr><td><b>HW address:</b></td><td><code>0x1278</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1278</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_rx_config</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_rx_config</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Configures bits to control behavior of the RX stats counters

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
    <td>rst_rx_stats</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | rst_rx_stats | 1 - Reset all RX stats counters |

### 2.12. eth_mac_0_regs.cntr_tx_fragments_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x1800</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1800</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_tx_fragments_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_tx_fragments_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for TX frames less than 64 bytes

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
    <td colspan="8" align="center">cntr_tx_fragments_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_fragments_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_fragments_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_fragments_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_fragments_lo | Least significant 32 bits of counter for TX frames less than 64 bytes |

### 2.13. eth_mac_0_regs.cntr_tx_fragments_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x1804</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1804</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_tx_fragments_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_tx_fragments_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for TX frames less than 64 bytes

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
    <td colspan="8" align="center">cntr_tx_fragments_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_fragments_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_fragments_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_fragments_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_fragments_hi | Most significant 32 bits of counter for TX frames less than 64 bytes |

### 2.14. eth_mac_0_regs.cntr_tx_jabbers_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x1808</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1808</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_tx_jabbers_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_tx_jabbers_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for TX frames over MTU size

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
    <td colspan="8" align="center">cntr_tx_jabbers_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_jabbers_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_jabbers_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_jabbers_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_jabbers_lo | Least significant 32 bits of counter for TX frames over MTU size |

### 2.15. eth_mac_0_regs.cntr_tx_jabbers_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x180c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x180c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_tx_jabbers_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_tx_jabbers_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for TX frames over MTU size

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
    <td colspan="8" align="center">cntr_tx_jabbers_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_jabbers_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_jabbers_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_jabbers_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_jabbers_hi | Most significant 32 bits of counter for TX frames over MTU size |

### 2.16. eth_mac_0_regs.cntr_tx_64b_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x1858</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1858</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_tx_64b_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_tx_64b_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for TX frames of 64-bytes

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
    <td colspan="8" align="center">cntr_tx_64b_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_64b_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_64b_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_64b_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_64b_lo | Least significant 32 bits of counter for TX frames of 64-bytes |

### 2.17. eth_mac_0_regs.cntr_tx_64b_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x185c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x185c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_tx_64b_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_tx_64b_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for TX frames of 64-bytes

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
    <td colspan="8" align="center">cntr_tx_64b_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_64b_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_64b_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_64b_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_64b_hi | Most significant 32 bits of counter for TX frames of 64-bytes |

### 2.18. eth_mac_0_regs.cntr_tx_65b_to_127b_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x1860</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1860</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_tx_65b_to_127b_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_tx_65b_to_127b_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for TX frames of 65-bytes to 127-bytes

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
    <td colspan="8" align="center">cntr_tx_65b_to_127b_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_65b_to_127b_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_65b_to_127b_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_65b_to_127b_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_65b_to_127b_lo | Least significant 32 bits of counter for TX frames of 65-bytes to 127-bytes |

### 2.19. eth_mac_0_regs.cntr_tx_65b_to_127b_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x1864</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1864</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_tx_65b_to_127b_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_tx_65b_to_127b_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for TX frames of 65-bytes to 127-bytes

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
    <td colspan="8" align="center">cntr_tx_65b_to_127b_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_65b_to_127b_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_65b_to_127b_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_65b_to_127b_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_65b_to_127b_hi | Most significant 32 bits of counter for TX frames of 65-bytes to 127-bytes |

### 2.20. eth_mac_0_regs.cntr_tx_128b_to_255b_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x1868</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1868</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_tx_128b_to_255b_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_tx_128b_to_255b_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for TX frames of 128-bytes to 255-bytes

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
    <td colspan="8" align="center">cntr_tx_128b_to_255b_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_128b_to_255b_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_128b_to_255b_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_128b_to_255b_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_128b_to_255b_lo | Least significant 32 bits of counter for TX frames of 128-bytes to 255-bytes |

### 2.21. eth_mac_0_regs.cntr_tx_128b_to_255b_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x186c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x186c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_tx_128b_to_255b_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_tx_128b_to_255b_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for TX frames of 128-bytes to 255-bytes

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
    <td colspan="8" align="center">cntr_tx_128b_to_255b_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_128b_to_255b_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_128b_to_255b_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_128b_to_255b_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_128b_to_255b_hi | Most significant 32 bits of counter for TX frames of 128-bytes to 255-bytes |

### 2.22. eth_mac_0_regs.cntr_tx_256b_to_511b_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x1870</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1870</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_tx_256b_to_511b_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_tx_256b_to_511b_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for TX frames of 256-bytes to 511-bytes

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
    <td colspan="8" align="center">cntr_tx_256b_to_511b_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_256b_to_511b_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_256b_to_511b_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_256b_to_511b_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_256b_to_511b_lo | Least significant 32 bits of counter for TX frames of 256-bytes to 511-bytes |

### 2.23. eth_mac_0_regs.cntr_tx_256b_to_511b_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x1874</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1874</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_tx_256b_to_511b_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_tx_256b_to_511b_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for TX frames of 256-bytes to 511-bytes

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
    <td colspan="8" align="center">cntr_tx_256b_to_511b_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_256b_to_511b_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_256b_to_511b_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_256b_to_511b_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_256b_to_511b_hi | Most significant 32 bits of counter for TX frames of 256-bytes to 511-bytes |

### 2.24. eth_mac_0_regs.cntr_tx_512b_to_1023b_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x1878</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1878</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_tx_512b_to_1023b_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_tx_512b_to_1023b_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for TX frames of 512-bytes to 1023-bytes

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
    <td colspan="8" align="center">cntr_tx_512b_to_1023b_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_512b_to_1023b_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_512b_to_1023b_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_512b_to_1023b_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_512b_to_1023b_lo | Least significant 32 bits of counter for TX frames of 512-bytes to 1023-bytes |

### 2.25. eth_mac_0_regs.cntr_tx_512b_to_1023b_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x187c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x187c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_tx_512b_to_1023b_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_tx_512b_to_1023b_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for TX frames of 512-bytes to 1023-bytes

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
    <td colspan="8" align="center">cntr_tx_512b_to_1023b_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_512b_to_1023b_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_512b_to_1023b_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_512b_to_1023b_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_512b_to_1023b_hi | Most significant 32 bits of counter for TX frames of 512-bytes to 1023-bytes |

### 2.26. eth_mac_0_regs.cntr_tx_1024b_to_1518b_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x1880</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1880</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_tx_1024b_to_1518b_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_tx_1024b_to_1518b_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for TX frames of 1024-bytes to 1518-bytes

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
    <td colspan="8" align="center">cntr_tx_1024b_to_1518b_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_1024b_to_1518b_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_1024b_to_1518b_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_1024b_to_1518b_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_1024b_to_1518b_lo | Least significant 32 bits of counter for TX frames of 1024-bytes to 1518-bytes |

### 2.27. eth_mac_0_regs.cntr_tx_1024b_to_1518b_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x1884</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1884</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_tx_1024b_to_1518b_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_tx_1024b_to_1518b_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for TX frames of 1024-bytes to 1518-bytes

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
    <td colspan="8" align="center">cntr_tx_1024b_to_1518b_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_1024b_to_1518b_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_1024b_to_1518b_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_1024b_to_1518b_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_1024b_to_1518b_hi | Most significant 32 bits of counter for TX frames of 1024-bytes to 1518-bytes |

### 2.28. eth_mac_0_regs.cntr_tx_1519b_to_maxb_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x1888</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1888</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_tx_1519b_to_maxb_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_tx_1519b_to_maxb_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for TX frames of 1519-bytes to max-bytes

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
    <td colspan="8" align="center">cntr_tx_1519b_to_maxb_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_1519b_to_maxb_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_1519b_to_maxb_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_1519b_to_maxb_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_1519b_to_maxb_lo | Least significant 32 bits of counter for TX frames of 1519-bytes to max-bytes |

### 2.29. eth_mac_0_regs.cntr_tx_1519b_to_maxb_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x188c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x188c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_tx_1519b_to_maxb_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_tx_1519b_to_maxb_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for TX frames of 1519-bytes to max-bytes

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
    <td colspan="8" align="center">cntr_tx_1519b_to_maxb_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_1519b_to_maxb_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_1519b_to_maxb_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_1519b_to_maxb_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_1519b_to_maxb_hi | Most significant 32 bits of counter for TX frames of 1519-bytes to max-bytes |

### 2.30. eth_mac_0_regs.cntr_tx_dropped_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x1910</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1910</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_tx_dropped_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_tx_dropped_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for TX frames dropped due to errors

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
    <td colspan="8" align="center">cntr_tx_dropped_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_dropped_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_dropped_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_dropped_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_dropped_lo | Least significant 32 bits of counter for TX frames dropped due to errors |

### 2.31. eth_mac_0_regs.cntr_tx_dropped_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x1914</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1914</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_tx_dropped_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_tx_dropped_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for TX frames dropped due to errors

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
    <td colspan="8" align="center">cntr_tx_dropped_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_dropped_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_dropped_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_dropped_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_dropped_hi | Most significant 32 bits of counter for TX frames dropped due to errors |

### 2.32. eth_mac_0_regs.cntr_rx_fragments_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x1934</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1934</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_rx_fragments_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_rx_fragments_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for RX frames less than 64 bytes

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
    <td colspan="8" align="center">cntr_rx_fragments_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_fragments_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_fragments_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_fragments_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_fragments_lo | Least significant 32 bits of counter for RX frames less than 64 bytes |

### 2.33. eth_mac_0_regs.cntr_rx_fragments_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x1938</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1938</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_rx_fragments_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_rx_fragments_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for RX frames less than 64 bytes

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
    <td colspan="8" align="center">cntr_rx_fragments_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_fragments_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_fragments_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_fragments_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_fragments_hi | Most significant 32 bits of counter for RX frames less than 64 bytes |

### 2.34. eth_mac_0_regs.cntr_rx_jabbers_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x193c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x193c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_rx_jabbers_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_rx_jabbers_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for RX frames over MTU size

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
    <td colspan="8" align="center">cntr_rx_jabbers_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_jabbers_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_jabbers_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_jabbers_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_jabbers_lo | Least significant 32 bits of counter for RX frames over MTU size |

### 2.35. eth_mac_0_regs.cntr_rx_jabbers_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x1940</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1940</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_rx_jabbers_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_rx_jabbers_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for RX frames over MTU size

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
    <td colspan="8" align="center">cntr_rx_jabbers_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_jabbers_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_jabbers_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_jabbers_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_jabbers_hi | Most significant 32 bits of counter for RX frames over MTU size |

### 2.36. eth_mac_0_regs.cntr_rx_fcs_errs_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x194c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x194c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_rx_fcs_errs_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_rx_fcs_errs_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for RX frames with invalid FCS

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
    <td colspan="8" align="center">cntr_rx_fcs_errs_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_fcs_errs_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_fcs_errs_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_fcs_errs_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_fcs_errs_lo | Least significant 32 bits of counter for RX frames with invalid FCS |

### 2.37. eth_mac_0_regs.cntr_rx_fcs_errs_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x1950</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1950</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_rx_fcs_errs_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_rx_fcs_errs_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for RX frames with invalid FCS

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
    <td colspan="8" align="center">cntr_rx_fcs_errs_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_fcs_errs_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_fcs_errs_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_fcs_errs_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_fcs_errs_hi | Most significant 32 bits of counter for RX frames with invalid FCS |

### 2.38. eth_mac_0_regs.cntr_rx_64b_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x198c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x198c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_rx_64b_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_rx_64b_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for RX frames of 64-bytes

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
    <td colspan="8" align="center">cntr_rx_64b_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_64b_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_64b_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_64b_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_64b_lo | Least significant 32 bits of counter for RX frames of 64-bytes |

### 2.39. eth_mac_0_regs.cntr_rx_64b_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x1990</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1990</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_rx_64b_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_rx_64b_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for RX frames of 64-bytes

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
    <td colspan="8" align="center">cntr_rx_64b_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_64b_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_64b_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_64b_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_64b_hi | Most significant 32 bits of counter for RX frames of 64-bytes |

### 2.40. eth_mac_0_regs.cntr_rx_65b_to_127b_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x1994</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1994</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_rx_65b_to_127b_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_rx_65b_to_127b_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for RX frames of 65-bytes to 127-bytes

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
    <td colspan="8" align="center">cntr_rx_65b_to_127b_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_65b_to_127b_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_65b_to_127b_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_65b_to_127b_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_65b_to_127b_lo | Least significant 32 bits of counter for RX frames of 65-bytes to 127-bytes |

### 2.41. eth_mac_0_regs.cntr_rx_65b_to_127b_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x1998</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1998</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_rx_65b_to_127b_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_rx_65b_to_127b_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for RX frames of 65-bytes to 127-bytes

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
    <td colspan="8" align="center">cntr_rx_65b_to_127b_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_65b_to_127b_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_65b_to_127b_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_65b_to_127b_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_65b_to_127b_hi | Most significant 32 bits of counter for RX frames of 65-bytes to 127-bytes |

### 2.42. eth_mac_0_regs.cntr_rx_128b_to_255b_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x199c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x199c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_rx_128b_to_255b_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_rx_128b_to_255b_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for RX frames of 128-bytes to 255-bytes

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
    <td colspan="8" align="center">cntr_rx_128b_to_255b_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_128b_to_255b_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_128b_to_255b_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_128b_to_255b_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_128b_to_255b_lo | Least significant 32 bits of counter for RX frames of 128-bytes to 255-bytes |

### 2.43. eth_mac_0_regs.cntr_rx_128b_to_255b_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x19a0</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x19a0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_rx_128b_to_255b_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_rx_128b_to_255b_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for RX frames of 128-bytes to 255-bytes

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
    <td colspan="8" align="center">cntr_rx_128b_to_255b_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_128b_to_255b_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_128b_to_255b_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_128b_to_255b_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_128b_to_255b_hi | Most significant 32 bits of counter for RX frames of 128-bytes to 255-bytes |

### 2.44. eth_mac_0_regs.cntr_rx_256b_to_511b_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x19a4</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x19a4</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_rx_256b_to_511b_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_rx_256b_to_511b_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for RX frames of 256-bytes to 511-bytes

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
    <td colspan="8" align="center">cntr_rx_256b_to_511b_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_256b_to_511b_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_256b_to_511b_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_256b_to_511b_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_256b_to_511b_lo | Least significant 32 bits of counter for RX frames of 256-bytes to 511-bytes |

### 2.45. eth_mac_0_regs.cntr_rx_256b_to_511b_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x19a8</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x19a8</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_rx_256b_to_511b_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_rx_256b_to_511b_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for RX frames of 256-bytes to 511-bytes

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
    <td colspan="8" align="center">cntr_rx_256b_to_511b_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_256b_to_511b_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_256b_to_511b_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_256b_to_511b_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_256b_to_511b_hi | Most significant 32 bits of counter for RX frames of 256-bytes to 511-bytes |

### 2.46. eth_mac_0_regs.cntr_rx_512b_to_1023b_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x19ac</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x19ac</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_rx_512b_to_1023b_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_rx_512b_to_1023b_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for RX frames of 512-bytes to 1023-bytes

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
    <td colspan="8" align="center">cntr_rx_512b_to_1023b_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_512b_to_1023b_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_512b_to_1023b_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_512b_to_1023b_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_512b_to_1023b_lo | Least significant 32 bits of counter for RX frames of 512-bytes to 1023-bytes |

### 2.47. eth_mac_0_regs.cntr_rx_512b_to_1023b_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x19b0</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x19b0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_rx_512b_to_1023b_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_rx_512b_to_1023b_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for RX frames of 512-bytes to 1023-bytes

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
    <td colspan="8" align="center">cntr_rx_512b_to_1023b_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_512b_to_1023b_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_512b_to_1023b_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_512b_to_1023b_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_512b_to_1023b_hi | Most significant 32 bits of counter for RX frames of 512-bytes to 1023-bytes |

### 2.48. eth_mac_0_regs.cntr_rx_1024b_to_1518b_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x19b4</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x19b4</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_rx_1024b_to_1518b_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_rx_1024b_to_1518b_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for RX frames of 1024-bytes to 1518-bytes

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
    <td colspan="8" align="center">cntr_rx_1024b_to_1518b_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_1024b_to_1518b_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_1024b_to_1518b_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_1024b_to_1518b_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_1024b_to_1518b_lo | Least significant 32 bits of counter for RX frames of 1024-bytes to 1518-bytes |

### 2.49. eth_mac_0_regs.cntr_rx_1024b_to_1518b_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x19b8</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x19b8</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_rx_1024b_to_1518b_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_rx_1024b_to_1518b_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for RX frames of 1024-bytes to 1518-bytes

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
    <td colspan="8" align="center">cntr_rx_1024b_to_1518b_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_1024b_to_1518b_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_1024b_to_1518b_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_1024b_to_1518b_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_1024b_to_1518b_hi | Most significant 32 bits of counter for RX frames of 1024-bytes to 1518-bytes |

### 2.50. eth_mac_0_regs.cntr_rx_1519b_to_maxb_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x19bc</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x19bc</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_rx_1519b_to_maxb_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_rx_1519b_to_maxb_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for RX frames of 1519-bytes to max-bytes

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
    <td colspan="8" align="center">cntr_rx_1519b_to_maxb_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_1519b_to_maxb_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_1519b_to_maxb_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_1519b_to_maxb_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_1519b_to_maxb_lo | Least significant 32 bits of counter for RX frames of 1519-bytes to max-bytes |

### 2.51. eth_mac_0_regs.cntr_rx_1519b_to_maxb_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x19c0</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x19c0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_rx_1519b_to_maxb_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_rx_1519b_to_maxb_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for RX frames of 1519-bytes to max-bytes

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
    <td colspan="8" align="center">cntr_rx_1519b_to_maxb_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_1519b_to_maxb_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_1519b_to_maxb_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_1519b_to_maxb_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_1519b_to_maxb_hi | Most significant 32 bits of counter for RX frames of 1519-bytes to max-bytes |

### 2.52. eth_mac_0_regs.cntr_rx_dropped_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x1a44</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1a44</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_rx_dropped_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_rx_dropped_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for RX frames dropped due to errors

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
    <td colspan="8" align="center">cntr_rx_dropped_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_dropped_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_dropped_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_dropped_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_dropped_lo | Least significant 32 bits of counter for RX frames dropped due to errors |

### 2.53. eth_mac_0_regs.cntr_rx_dropped_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x1a48</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1a48</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_cntr_rx_dropped_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.cntr_rx_dropped_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for RX frames dropped due to errors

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
    <td colspan="8" align="center">cntr_rx_dropped_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_dropped_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_dropped_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_dropped_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_dropped_hi | Most significant 32 bits of counter for RX frames dropped due to errors |

### 2.54. eth_mac_0_regs.xcvr_lbpk

<table>
<tr><td><b>HW address:</b></td><td><code>0x6070</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x6070</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_regs_xcvr_lbpk</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_regs.xcvr_lbpk</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Sets loopback for the XCVR lane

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
    <td>lpbk_en</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | lpbk_en | 0 - Normal operations; 1 - Near End Loopback (TX to RX); put MAC into reset to change |

### 2.55. eth_mac_1_regs.gui_options

<table>
<tr><td><b>HW address:</b></td><td><code>0x10100</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x100</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_gui_options</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.gui_options</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

IP config as specified in Quartus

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
    <td>num_lanes[3:3]</td>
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
    <td colspan="3" align="center">num_lanes[2:0]</td>
    <td>xcvr_type</td>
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
    <td>modulation_type</td>
    <td>anlt_enable</td>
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
    <td colspan="3" align="center">eth_rate[2:0]</td>
    <td colspan="3" align="center">tile_name[2:0]</td>
    <td colspan="2" align="center">device_name[1:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 1:0 | device_name | 0 - Reserved; 1 - Intel Agilex |
| 4:2 | tile_name | 0...2 - Reserved; 3 - F-Tile; 4...7 - Reserved |
| 7:5 | eth_rate | 0 - 10G; 1 - 25G; 2 - 40G; 3 - 50G; 4 - 100G; 5 - 200G; 6 - 400G; 7 - Reserved |
| 8 | anlt_enable | 0 - disabled; 1 - enabled |
| 9 | modulation_type | 0 - NRS; 1 - PAM-4 |
| 20 | xcvr_type | 0 - FGT; 1 - FHT |
| 24:21 | num_lanes | number of lanes |

### 2.56. eth_mac_1_regs.qhip_scratch

<table>
<tr><td><b>HW address:</b></td><td><code>0x10104</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x104</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_qhip_scratch</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.qhip_scratch</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

scratch register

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
    <td colspan="8" align="center">qhip_scratch[31:24]</td>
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
    <td colspan="8" align="center">qhip_scratch[23:16]</td>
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
    <td colspan="8" align="center">qhip_scratch[15:8]</td>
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
    <td colspan="8" align="center">qhip_scratch[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | qhip_scratch | scratch register |

### 2.57. eth_mac_1_regs.soft_reset_ctrl

<table>
<tr><td><b>HW address:</b></td><td><code>0x10108</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x108</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_soft_reset_ctrl</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.soft_reset_ctrl</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Soft resets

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
    <td>rx_rst</td>
    <td>tx_rst</td>
    <td>eio_sys_rst</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | eio_sys_rst | 1 - soft global reset (datapath and all CSR registers) |
| 1 | tx_rst | 1 - soft tx datapath reset |
| 2 | rx_rst | 1 - soft rx datapath reset |

### 2.58. eth_mac_1_regs.reset_status

<table>
<tr><td><b>HW address:</b></td><td><code>0x1010c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x10c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_reset_status</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.reset_status</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Reset Status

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
| 0 | rst_ack_n | 1 - ACK that reset completed |
| 1 | tx_rst_ack_n | 1 - ACK that reset completed |
| 2 | rx_rst_ack_n | 1 - ACK that reset completed |

### 2.59. eth_mac_1_regs.phy_tx_pll_locked

<table>
<tr><td><b>HW address:</b></td><td><code>0x10110</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x110</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_phy_tx_pll_locked</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.phy_tx_pll_locked</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

TX PLL Locked Status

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
    <td colspan="8" align="center">tx_pll_locked[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 7:0 | tx_pll_locked | one TX PLL per physical lane; 1 - PLL is locked |

### 2.60. eth_mac_1_regs.phy_rx_cdr_pll_locked

<table>
<tr><td><b>HW address:</b></td><td><code>0x10114</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x114</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_phy_rx_cdr_pll_locked</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.phy_rx_cdr_pll_locked</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

RX CDR PLL Locked Status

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
    <td colspan="8" align="center">rx_cdr_pll_locked[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 7:0 | rx_cdr_pll_locked | one RX CDR PLL per physical lane; 1 - PLL is locked |

### 2.61. eth_mac_1_regs.pcs_status

<table>
<tr><td><b>HW address:</b></td><td><code>0x10118</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x118</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_pcs_status</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.pcs_status</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

PCS Status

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
    <td>rx_pcs_ready</td>
    <td>tx_lanes_stable</td>
    <td>-</td>
    <td>deskew_status</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | deskew_status | 0 - RX EMIB not currently deskewed; 1 - RX EMIB is deskewed |
| 2 | tx_lanes_stable | 1 - TX datapath is ready |
| 3 | rx_pcs_ready | 3 - RX datapath is ready |

### 2.62. eth_mac_1_regs.config_ctrl

<table>
<tr><td><b>HW address:</b></td><td><code>0x11000</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1000</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_config_ctrl</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.config_ctrl</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Configures control register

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
    <td>rx_shadow_req</td>
    <td>tx_shadow_req</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | tx_shadow_req | 0 - Normal operations; 1 - Freeze all TX stats (resets internal counters) |
| 1 | rx_shadow_req | 0 - Normal operations; 1 - Freeze all RX stats (resets internal counters) |

### 2.63. eth_mac_1_regs.rxmac_ehip_cfg

<table>
<tr><td><b>HW address:</b></td><td><code>0x11228</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1228</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_rxmac_ehip_cfg</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.rxmac_ehip_cfg</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Configures EHIP specific RX MAC features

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
    <td colspan="2" align="center">mac_lb_mode[1:0]</td>
    <td>-</td>
    <td>-</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 3:2 | mac_lb_mode | 0 - Normal operations; 1 - Near End Loopback (MAC TX to MAC RX); put MAC into reset to change |

### 2.64. eth_mac_1_regs.cntr_tx_config

<table>
<tr><td><b>HW address:</b></td><td><code>0x11274</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1274</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_tx_config</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_tx_config</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Configures bits to control behavior of the TX stats counters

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
    <td>rst_tx_stats</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | rst_tx_stats | 1 - Reset all TX stats counters |

### 2.65. eth_mac_1_regs.cntr_rx_config

<table>
<tr><td><b>HW address:</b></td><td><code>0x11278</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1278</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_rx_config</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_rx_config</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Configures bits to control behavior of the RX stats counters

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
    <td>rst_rx_stats</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | rst_rx_stats | 1 - Reset all RX stats counters |

### 2.66. eth_mac_1_regs.cntr_tx_fragments_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x11800</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1800</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_tx_fragments_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_tx_fragments_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for TX frames less than 64 bytes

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
    <td colspan="8" align="center">cntr_tx_fragments_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_fragments_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_fragments_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_fragments_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_fragments_lo | Least significant 32 bits of counter for TX frames less than 64 bytes |

### 2.67. eth_mac_1_regs.cntr_tx_fragments_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x11804</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1804</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_tx_fragments_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_tx_fragments_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for TX frames less than 64 bytes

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
    <td colspan="8" align="center">cntr_tx_fragments_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_fragments_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_fragments_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_fragments_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_fragments_hi | Most significant 32 bits of counter for TX frames less than 64 bytes |

### 2.68. eth_mac_1_regs.cntr_tx_jabbers_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x11808</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1808</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_tx_jabbers_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_tx_jabbers_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for TX frames over MTU size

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
    <td colspan="8" align="center">cntr_tx_jabbers_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_jabbers_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_jabbers_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_jabbers_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_jabbers_lo | Least significant 32 bits of counter for TX frames over MTU size |

### 2.69. eth_mac_1_regs.cntr_tx_jabbers_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x1180c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x180c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_tx_jabbers_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_tx_jabbers_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for TX frames over MTU size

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
    <td colspan="8" align="center">cntr_tx_jabbers_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_jabbers_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_jabbers_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_jabbers_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_jabbers_hi | Most significant 32 bits of counter for TX frames over MTU size |

### 2.70. eth_mac_1_regs.cntr_tx_64b_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x11858</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1858</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_tx_64b_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_tx_64b_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for TX frames of 64-bytes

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
    <td colspan="8" align="center">cntr_tx_64b_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_64b_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_64b_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_64b_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_64b_lo | Least significant 32 bits of counter for TX frames of 64-bytes |

### 2.71. eth_mac_1_regs.cntr_tx_64b_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x1185c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x185c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_tx_64b_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_tx_64b_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for TX frames of 64-bytes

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
    <td colspan="8" align="center">cntr_tx_64b_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_64b_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_64b_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_64b_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_64b_hi | Most significant 32 bits of counter for TX frames of 64-bytes |

### 2.72. eth_mac_1_regs.cntr_tx_65b_to_127b_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x11860</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1860</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_tx_65b_to_127b_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_tx_65b_to_127b_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for TX frames of 65-bytes to 127-bytes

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
    <td colspan="8" align="center">cntr_tx_65b_to_127b_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_65b_to_127b_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_65b_to_127b_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_65b_to_127b_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_65b_to_127b_lo | Least significant 32 bits of counter for TX frames of 65-bytes to 127-bytes |

### 2.73. eth_mac_1_regs.cntr_tx_65b_to_127b_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x11864</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1864</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_tx_65b_to_127b_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_tx_65b_to_127b_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for TX frames of 65-bytes to 127-bytes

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
    <td colspan="8" align="center">cntr_tx_65b_to_127b_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_65b_to_127b_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_65b_to_127b_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_65b_to_127b_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_65b_to_127b_hi | Most significant 32 bits of counter for TX frames of 65-bytes to 127-bytes |

### 2.74. eth_mac_1_regs.cntr_tx_128b_to_255b_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x11868</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1868</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_tx_128b_to_255b_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_tx_128b_to_255b_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for TX frames of 128-bytes to 255-bytes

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
    <td colspan="8" align="center">cntr_tx_128b_to_255b_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_128b_to_255b_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_128b_to_255b_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_128b_to_255b_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_128b_to_255b_lo | Least significant 32 bits of counter for TX frames of 128-bytes to 255-bytes |

### 2.75. eth_mac_1_regs.cntr_tx_128b_to_255b_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x1186c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x186c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_tx_128b_to_255b_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_tx_128b_to_255b_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for TX frames of 128-bytes to 255-bytes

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
    <td colspan="8" align="center">cntr_tx_128b_to_255b_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_128b_to_255b_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_128b_to_255b_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_128b_to_255b_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_128b_to_255b_hi | Most significant 32 bits of counter for TX frames of 128-bytes to 255-bytes |

### 2.76. eth_mac_1_regs.cntr_tx_256b_to_511b_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x11870</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1870</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_tx_256b_to_511b_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_tx_256b_to_511b_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for TX frames of 256-bytes to 511-bytes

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
    <td colspan="8" align="center">cntr_tx_256b_to_511b_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_256b_to_511b_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_256b_to_511b_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_256b_to_511b_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_256b_to_511b_lo | Least significant 32 bits of counter for TX frames of 256-bytes to 511-bytes |

### 2.77. eth_mac_1_regs.cntr_tx_256b_to_511b_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x11874</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1874</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_tx_256b_to_511b_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_tx_256b_to_511b_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for TX frames of 256-bytes to 511-bytes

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
    <td colspan="8" align="center">cntr_tx_256b_to_511b_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_256b_to_511b_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_256b_to_511b_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_256b_to_511b_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_256b_to_511b_hi | Most significant 32 bits of counter for TX frames of 256-bytes to 511-bytes |

### 2.78. eth_mac_1_regs.cntr_tx_512b_to_1023b_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x11878</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1878</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_tx_512b_to_1023b_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_tx_512b_to_1023b_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for TX frames of 512-bytes to 1023-bytes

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
    <td colspan="8" align="center">cntr_tx_512b_to_1023b_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_512b_to_1023b_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_512b_to_1023b_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_512b_to_1023b_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_512b_to_1023b_lo | Least significant 32 bits of counter for TX frames of 512-bytes to 1023-bytes |

### 2.79. eth_mac_1_regs.cntr_tx_512b_to_1023b_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x1187c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x187c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_tx_512b_to_1023b_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_tx_512b_to_1023b_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for TX frames of 512-bytes to 1023-bytes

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
    <td colspan="8" align="center">cntr_tx_512b_to_1023b_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_512b_to_1023b_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_512b_to_1023b_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_512b_to_1023b_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_512b_to_1023b_hi | Most significant 32 bits of counter for TX frames of 512-bytes to 1023-bytes |

### 2.80. eth_mac_1_regs.cntr_tx_1024b_to_1518b_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x11880</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1880</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_tx_1024b_to_1518b_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_tx_1024b_to_1518b_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for TX frames of 1024-bytes to 1518-bytes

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
    <td colspan="8" align="center">cntr_tx_1024b_to_1518b_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_1024b_to_1518b_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_1024b_to_1518b_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_1024b_to_1518b_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_1024b_to_1518b_lo | Least significant 32 bits of counter for TX frames of 1024-bytes to 1518-bytes |

### 2.81. eth_mac_1_regs.cntr_tx_1024b_to_1518b_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x11884</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1884</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_tx_1024b_to_1518b_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_tx_1024b_to_1518b_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for TX frames of 1024-bytes to 1518-bytes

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
    <td colspan="8" align="center">cntr_tx_1024b_to_1518b_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_1024b_to_1518b_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_1024b_to_1518b_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_1024b_to_1518b_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_1024b_to_1518b_hi | Most significant 32 bits of counter for TX frames of 1024-bytes to 1518-bytes |

### 2.82. eth_mac_1_regs.cntr_tx_1519b_to_maxb_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x11888</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1888</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_tx_1519b_to_maxb_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_tx_1519b_to_maxb_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for TX frames of 1519-bytes to max-bytes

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
    <td colspan="8" align="center">cntr_tx_1519b_to_maxb_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_1519b_to_maxb_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_1519b_to_maxb_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_1519b_to_maxb_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_1519b_to_maxb_lo | Least significant 32 bits of counter for TX frames of 1519-bytes to max-bytes |

### 2.83. eth_mac_1_regs.cntr_tx_1519b_to_maxb_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x1188c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x188c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_tx_1519b_to_maxb_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_tx_1519b_to_maxb_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for TX frames of 1519-bytes to max-bytes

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
    <td colspan="8" align="center">cntr_tx_1519b_to_maxb_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_1519b_to_maxb_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_1519b_to_maxb_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_1519b_to_maxb_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_1519b_to_maxb_hi | Most significant 32 bits of counter for TX frames of 1519-bytes to max-bytes |

### 2.84. eth_mac_1_regs.cntr_tx_dropped_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x11910</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1910</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_tx_dropped_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_tx_dropped_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for TX frames dropped due to errors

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
    <td colspan="8" align="center">cntr_tx_dropped_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_dropped_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_dropped_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_dropped_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_dropped_lo | Least significant 32 bits of counter for TX frames dropped due to errors |

### 2.85. eth_mac_1_regs.cntr_tx_dropped_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x11914</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1914</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_tx_dropped_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_tx_dropped_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for TX frames dropped due to errors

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
    <td colspan="8" align="center">cntr_tx_dropped_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_tx_dropped_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_tx_dropped_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_tx_dropped_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_tx_dropped_hi | Most significant 32 bits of counter for TX frames dropped due to errors |

### 2.86. eth_mac_1_regs.cntr_rx_fragments_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x11934</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1934</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_rx_fragments_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_rx_fragments_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for RX frames less than 64 bytes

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
    <td colspan="8" align="center">cntr_rx_fragments_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_fragments_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_fragments_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_fragments_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_fragments_lo | Least significant 32 bits of counter for RX frames less than 64 bytes |

### 2.87. eth_mac_1_regs.cntr_rx_fragments_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x11938</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1938</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_rx_fragments_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_rx_fragments_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for RX frames less than 64 bytes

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
    <td colspan="8" align="center">cntr_rx_fragments_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_fragments_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_fragments_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_fragments_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_fragments_hi | Most significant 32 bits of counter for RX frames less than 64 bytes |

### 2.88. eth_mac_1_regs.cntr_rx_jabbers_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x1193c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x193c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_rx_jabbers_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_rx_jabbers_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for RX frames over MTU size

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
    <td colspan="8" align="center">cntr_rx_jabbers_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_jabbers_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_jabbers_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_jabbers_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_jabbers_lo | Least significant 32 bits of counter for RX frames over MTU size |

### 2.89. eth_mac_1_regs.cntr_rx_jabbers_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x11940</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1940</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_rx_jabbers_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_rx_jabbers_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for RX frames over MTU size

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
    <td colspan="8" align="center">cntr_rx_jabbers_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_jabbers_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_jabbers_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_jabbers_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_jabbers_hi | Most significant 32 bits of counter for RX frames over MTU size |

### 2.90. eth_mac_1_regs.cntr_rx_fcs_errs_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x1194c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x194c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_rx_fcs_errs_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_rx_fcs_errs_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for RX frames with invalid FCS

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
    <td colspan="8" align="center">cntr_rx_fcs_errs_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_fcs_errs_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_fcs_errs_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_fcs_errs_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_fcs_errs_lo | Least significant 32 bits of counter for RX frames with invalid FCS |

### 2.91. eth_mac_1_regs.cntr_rx_fcs_errs_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x11950</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1950</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_rx_fcs_errs_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_rx_fcs_errs_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for RX frames with invalid FCS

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
    <td colspan="8" align="center">cntr_rx_fcs_errs_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_fcs_errs_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_fcs_errs_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_fcs_errs_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_fcs_errs_hi | Most significant 32 bits of counter for RX frames with invalid FCS |

### 2.92. eth_mac_1_regs.cntr_rx_64b_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x1198c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x198c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_rx_64b_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_rx_64b_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for RX frames of 64-bytes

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
    <td colspan="8" align="center">cntr_rx_64b_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_64b_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_64b_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_64b_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_64b_lo | Least significant 32 bits of counter for RX frames of 64-bytes |

### 2.93. eth_mac_1_regs.cntr_rx_64b_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x11990</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1990</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_rx_64b_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_rx_64b_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for RX frames of 64-bytes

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
    <td colspan="8" align="center">cntr_rx_64b_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_64b_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_64b_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_64b_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_64b_hi | Most significant 32 bits of counter for RX frames of 64-bytes |

### 2.94. eth_mac_1_regs.cntr_rx_65b_to_127b_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x11994</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1994</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_rx_65b_to_127b_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_rx_65b_to_127b_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for RX frames of 65-bytes to 127-bytes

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
    <td colspan="8" align="center">cntr_rx_65b_to_127b_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_65b_to_127b_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_65b_to_127b_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_65b_to_127b_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_65b_to_127b_lo | Least significant 32 bits of counter for RX frames of 65-bytes to 127-bytes |

### 2.95. eth_mac_1_regs.cntr_rx_65b_to_127b_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x11998</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1998</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_rx_65b_to_127b_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_rx_65b_to_127b_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for RX frames of 65-bytes to 127-bytes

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
    <td colspan="8" align="center">cntr_rx_65b_to_127b_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_65b_to_127b_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_65b_to_127b_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_65b_to_127b_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_65b_to_127b_hi | Most significant 32 bits of counter for RX frames of 65-bytes to 127-bytes |

### 2.96. eth_mac_1_regs.cntr_rx_128b_to_255b_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x1199c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x199c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_rx_128b_to_255b_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_rx_128b_to_255b_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for RX frames of 128-bytes to 255-bytes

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
    <td colspan="8" align="center">cntr_rx_128b_to_255b_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_128b_to_255b_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_128b_to_255b_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_128b_to_255b_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_128b_to_255b_lo | Least significant 32 bits of counter for RX frames of 128-bytes to 255-bytes |

### 2.97. eth_mac_1_regs.cntr_rx_128b_to_255b_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x119a0</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x19a0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_rx_128b_to_255b_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_rx_128b_to_255b_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for RX frames of 128-bytes to 255-bytes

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
    <td colspan="8" align="center">cntr_rx_128b_to_255b_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_128b_to_255b_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_128b_to_255b_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_128b_to_255b_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_128b_to_255b_hi | Most significant 32 bits of counter for RX frames of 128-bytes to 255-bytes |

### 2.98. eth_mac_1_regs.cntr_rx_256b_to_511b_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x119a4</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x19a4</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_rx_256b_to_511b_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_rx_256b_to_511b_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for RX frames of 256-bytes to 511-bytes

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
    <td colspan="8" align="center">cntr_rx_256b_to_511b_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_256b_to_511b_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_256b_to_511b_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_256b_to_511b_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_256b_to_511b_lo | Least significant 32 bits of counter for RX frames of 256-bytes to 511-bytes |

### 2.99. eth_mac_1_regs.cntr_rx_256b_to_511b_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x119a8</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x19a8</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_rx_256b_to_511b_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_rx_256b_to_511b_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for RX frames of 256-bytes to 511-bytes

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
    <td colspan="8" align="center">cntr_rx_256b_to_511b_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_256b_to_511b_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_256b_to_511b_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_256b_to_511b_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_256b_to_511b_hi | Most significant 32 bits of counter for RX frames of 256-bytes to 511-bytes |

### 2.100. eth_mac_1_regs.cntr_rx_512b_to_1023b_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x119ac</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x19ac</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_rx_512b_to_1023b_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_rx_512b_to_1023b_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for RX frames of 512-bytes to 1023-bytes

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
    <td colspan="8" align="center">cntr_rx_512b_to_1023b_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_512b_to_1023b_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_512b_to_1023b_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_512b_to_1023b_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_512b_to_1023b_lo | Least significant 32 bits of counter for RX frames of 512-bytes to 1023-bytes |

### 2.101. eth_mac_1_regs.cntr_rx_512b_to_1023b_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x119b0</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x19b0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_rx_512b_to_1023b_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_rx_512b_to_1023b_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for RX frames of 512-bytes to 1023-bytes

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
    <td colspan="8" align="center">cntr_rx_512b_to_1023b_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_512b_to_1023b_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_512b_to_1023b_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_512b_to_1023b_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_512b_to_1023b_hi | Most significant 32 bits of counter for RX frames of 512-bytes to 1023-bytes |

### 2.102. eth_mac_1_regs.cntr_rx_1024b_to_1518b_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x119b4</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x19b4</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_rx_1024b_to_1518b_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_rx_1024b_to_1518b_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for RX frames of 1024-bytes to 1518-bytes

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
    <td colspan="8" align="center">cntr_rx_1024b_to_1518b_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_1024b_to_1518b_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_1024b_to_1518b_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_1024b_to_1518b_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_1024b_to_1518b_lo | Least significant 32 bits of counter for RX frames of 1024-bytes to 1518-bytes |

### 2.103. eth_mac_1_regs.cntr_rx_1024b_to_1518b_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x119b8</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x19b8</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_rx_1024b_to_1518b_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_rx_1024b_to_1518b_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for RX frames of 1024-bytes to 1518-bytes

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
    <td colspan="8" align="center">cntr_rx_1024b_to_1518b_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_1024b_to_1518b_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_1024b_to_1518b_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_1024b_to_1518b_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_1024b_to_1518b_hi | Most significant 32 bits of counter for RX frames of 1024-bytes to 1518-bytes |

### 2.104. eth_mac_1_regs.cntr_rx_1519b_to_maxb_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x119bc</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x19bc</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_rx_1519b_to_maxb_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_rx_1519b_to_maxb_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for RX frames of 1519-bytes to max-bytes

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
    <td colspan="8" align="center">cntr_rx_1519b_to_maxb_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_1519b_to_maxb_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_1519b_to_maxb_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_1519b_to_maxb_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_1519b_to_maxb_lo | Least significant 32 bits of counter for RX frames of 1519-bytes to max-bytes |

### 2.105. eth_mac_1_regs.cntr_rx_1519b_to_maxb_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x119c0</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x19c0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_rx_1519b_to_maxb_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_rx_1519b_to_maxb_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for RX frames of 1519-bytes to max-bytes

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
    <td colspan="8" align="center">cntr_rx_1519b_to_maxb_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_1519b_to_maxb_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_1519b_to_maxb_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_1519b_to_maxb_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_1519b_to_maxb_hi | Most significant 32 bits of counter for RX frames of 1519-bytes to max-bytes |

### 2.106. eth_mac_1_regs.cntr_rx_dropped_lo

<table>
<tr><td><b>HW address:</b></td><td><code>0x11a44</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1a44</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_rx_dropped_lo</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_rx_dropped_lo</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Least significant 32 bits of counter for RX frames dropped due to errors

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
    <td colspan="8" align="center">cntr_rx_dropped_lo[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_dropped_lo[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_dropped_lo[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_dropped_lo[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_dropped_lo | Least significant 32 bits of counter for RX frames dropped due to errors |

### 2.107. eth_mac_1_regs.cntr_rx_dropped_hi

<table>
<tr><td><b>HW address:</b></td><td><code>0x11a48</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1a48</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_cntr_rx_dropped_hi</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.cntr_rx_dropped_hi</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Most significant 32 bits of counter for RX frames dropped due to errors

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
    <td colspan="8" align="center">cntr_rx_dropped_hi[31:24]</td>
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
    <td colspan="8" align="center">cntr_rx_dropped_hi[23:16]</td>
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
    <td colspan="8" align="center">cntr_rx_dropped_hi[15:8]</td>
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
    <td colspan="8" align="center">cntr_rx_dropped_hi[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 31:0 | cntr_rx_dropped_hi | Most significant 32 bits of counter for RX frames dropped due to errors |

### 2.108. eth_mac_1_regs.xcvr_lbpk

<table>
<tr><td><b>HW address:</b></td><td><code>0x16070</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x6070</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_regs_xcvr_lbpk</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_regs.xcvr_lbpk</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

Sets loopback for the XCVR lane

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
    <td>lpbk_en</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 0 | lpbk_en | 0 - Normal operations; 1 - Near End Loopback (TX to RX); put MAC into reset to change |

### 2.109. eth_xcvr_n_regs.xcvr_link_test_ctrl

<table>
<tr><td><b>HW address:</b></td><td><code>0x2003c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x3c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_xcvr_n_regs_xcvr_link_test_ctrl</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_xcvr_n_regs.xcvr_link_test_ctrl</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

XCVR link test reg (upperAddr:0x9)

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
    <td colspan="8" align="center">data[15:8]</td>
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
    <td colspan="8" align="center">data[7:0]</td>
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
    <td colspan="8" align="center">cmd[15:8]</td>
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
    <td colspan="8" align="center">cmd[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 15:0 | cmd | Command (Commands undocumented by Intel) |
| 31:16 | data | Data (Data undocumented by Intel) |

### 2.110. eth_xcvr_n_regs.xcvr_phy_test_ctrl

<table>
<tr><td><b>HW address:</b></td><td><code>0x20040</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x40</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_xcvr_n_regs_xcvr_phy_test_ctrl</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_xcvr_n_regs.xcvr_phy_test_ctrl</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read/write</code></td></tr>
</table>

XCVR phy test reg (upperAddr:0x9)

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
    <td colspan="8" align="center">data[15:8]</td>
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
    <td colspan="8" align="center">data[7:0]</td>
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
    <td colspan="8" align="center">cmd[15:8]</td>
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
    <td colspan="8" align="center">cmd[7:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 15:0 | cmd | Command (Commands undocumented by Intel) |
| 31:16 | data | Data (Data undocumented by Intel) |

### 2.111. eth_xcvr_n_regs.cfg_lane_number

<table>
<tr><td><b>HW address:</b></td><td><code>0x2fffc</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0xfffc</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_xcvr_n_regs_cfg_lane_number</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_xcvr_n_regs.cfg_lane_number</code></td></tr>
<tr><td><b>Access:</b></td><td><code>read-only</code></td></tr>
</table>

Lane identifiers for the XCVR (upperAddr:0xF)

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
    <td colspan="2" align="center">quad_id[1:0]</td>
    <td colspan="2" align="center">lane_id[1:0]</td>
  </tr>
</table>

| Bits | Name | Description |
| --- | --- | --- |
| 1:0 | lane_id | Lane number assigned to the XCVR |
| 3:2 | quad_id | Quad the lane exists in |

### 2.112. eth_mac_0_ip_adapter.ip_resets.ResetControl

<table>
<tr><td><b>HW address:</b></td><td><code>0x30000</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_ip_adapter_ip_resets_ResetControl</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_ip_adapter.ip_resets.ResetControl</code></td></tr>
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

### 2.113. eth_mac_0_ip_adapter.ip_resets.ResetStatus

<table>
<tr><td><b>HW address:</b></td><td><code>0x30004</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x4</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_ip_adapter_ip_resets_ResetStatus</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_ip_adapter.ip_resets.ResetStatus</code></td></tr>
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

### 2.114. eth_mac_0_ip_adapter.ip_reset_acks

<table>
<tr><td><b>HW address:</b></td><td><code>0x30008</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x8</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_ip_adapter_ip_reset_acks</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_ip_adapter.ip_reset_acks</code></td></tr>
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

### 2.115. eth_mac_0_ip_adapter.ip_tx_stats

<table>
<tr><td><b>HW address:</b></td><td><code>0x3000c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0xc</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_ip_adapter_ip_tx_stats</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_ip_adapter.ip_tx_stats</code></td></tr>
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

### 2.116. eth_mac_0_ip_adapter.ip_rx_stats

<table>
<tr><td><b>HW address:</b></td><td><code>0x30010</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x10</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_ip_adapter_ip_rx_stats</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_ip_adapter.ip_rx_stats</code></td></tr>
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

### 2.117. eth_mac_0_ip_adapter.data_path_ctrl

<table>
<tr><td><b>HW address:</b></td><td><code>0x30014</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x14</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_ip_adapter_data_path_ctrl</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_ip_adapter.data_path_ctrl</code></td></tr>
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

### 2.118. eth_mac_0_ip_adapter.avl_bus_ctrl

<table>
<tr><td><b>HW address:</b></td><td><code>0x30018</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x18</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_ip_adapter_avl_bus_ctrl</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_ip_adapter.avl_bus_ctrl</code></td></tr>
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

### 2.119. eth_mac_0_ip_adapter.xcvr_regs_ctrl

<table>
<tr><td><b>HW address:</b></td><td><code>0x3001c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_0_ip_adapter_xcvr_regs_ctrl</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_0_ip_adapter.xcvr_regs_ctrl</code></td></tr>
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

### 2.120. eth_mac_1_ip_adapter.ip_resets.ResetControl

<table>
<tr><td><b>HW address:</b></td><td><code>0x30020</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x0</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_ip_adapter_ip_resets_ResetControl</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_ip_adapter.ip_resets.ResetControl</code></td></tr>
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

### 2.121. eth_mac_1_ip_adapter.ip_resets.ResetStatus

<table>
<tr><td><b>HW address:</b></td><td><code>0x30024</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x4</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_ip_adapter_ip_resets_ResetStatus</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_ip_adapter.ip_resets.ResetStatus</code></td></tr>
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

### 2.122. eth_mac_1_ip_adapter.ip_reset_acks

<table>
<tr><td><b>HW address:</b></td><td><code>0x30028</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x8</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_ip_adapter_ip_reset_acks</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_ip_adapter.ip_reset_acks</code></td></tr>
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

### 2.123. eth_mac_1_ip_adapter.ip_tx_stats

<table>
<tr><td><b>HW address:</b></td><td><code>0x3002c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0xc</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_ip_adapter_ip_tx_stats</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_ip_adapter.ip_tx_stats</code></td></tr>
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

### 2.124. eth_mac_1_ip_adapter.ip_rx_stats

<table>
<tr><td><b>HW address:</b></td><td><code>0x30030</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x10</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_ip_adapter_ip_rx_stats</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_ip_adapter.ip_rx_stats</code></td></tr>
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

### 2.125. eth_mac_1_ip_adapter.data_path_ctrl

<table>
<tr><td><b>HW address:</b></td><td><code>0x30034</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x14</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_ip_adapter_data_path_ctrl</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_ip_adapter.data_path_ctrl</code></td></tr>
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

### 2.126. eth_mac_1_ip_adapter.avl_bus_ctrl

<table>
<tr><td><b>HW address:</b></td><td><code>0x30038</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x18</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_ip_adapter_avl_bus_ctrl</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_ip_adapter.avl_bus_ctrl</code></td></tr>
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

### 2.127. eth_mac_1_ip_adapter.xcvr_regs_ctrl

<table>
<tr><td><b>HW address:</b></td><td><code>0x3003c</code></td></tr>
<tr><td><b>Block offset:</b></td><td><code>0x1c</code></td></tr>
<tr><td><b>HDL prefix:</b></td><td><code>eth_mac_1_ip_adapter_xcvr_regs_ctrl</code></td></tr>
<tr><td><b>C prefix:</b></td><td><code>eth_mac_1_ip_adapter.xcvr_regs_ctrl</code></td></tr>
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

