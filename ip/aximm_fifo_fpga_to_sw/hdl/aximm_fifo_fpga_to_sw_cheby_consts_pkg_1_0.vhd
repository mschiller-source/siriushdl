package aximm_fifo_fpga_to_sw_cheby_1_0_consts_pkg is
  constant c_AXIMM_FIFO_FPGA_TO_SW_SIZE : Natural := 24;
  constant c_AXIMM_FIFO_FPGA_TO_SW_INPUTRESET_ADDR : Natural := 16#0#;
  constant c_ADDR_MASK_AXIMM_FIFO_FPGA_TO_SW_INPUTRESET : Natural := 16#18#;
  constant c_AXIMM_FIFO_FPGA_TO_SW_INPUTRESET_SIZE : Natural := 8;
  constant c_AXIMM_FIFO_FPGA_TO_SW_FIFO_DATA_ADDR : Natural := 16#8#;
  constant c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_ADDR : Natural := 16#c#;
  constant c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_FIFO_FULL_OFFSET : Natural := 0;
  constant c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_FIFO_EMPTY_OFFSET : Natural := 1;
  constant c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_FIFO_OVERFLOW_OFFSET : Natural := 2;
  constant c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_FIFO_UNDERFLOW_OFFSET : Natural := 3;
  constant c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_FIFO_RESET_OFFSET : Natural := 31;
  constant c_AXIMM_FIFO_FPGA_TO_SW_FIFO_SIZE_ADDR : Natural := 16#10#;
  constant c_AXIMM_FIFO_FPGA_TO_SW_FIFO_COUNT_ADDR : Natural := 16#14#;
end package aximm_fifo_fpga_to_sw_cheby_1_0_consts_pkg;
