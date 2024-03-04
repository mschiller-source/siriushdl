package dbe_proto_top_cheby_1_0_consts_pkg is
  constant c_DBE_PROTO_TOP_SIZE : Natural := 6144;
  constant c_DBE_PROTO_TOP_DBE_INPUT_PROCESSOR_ADDR : Natural := 16#0#;
  constant c_ADDR_MASK_DBE_PROTO_TOP_DBE_INPUT_PROCESSOR : Natural := 16#1800#;
  constant c_DBE_PROTO_TOP_DBE_INPUT_PROCESSOR_SIZE : Natural := 2048;
  constant c_DBE_PROTO_TOP_FFT_PROCESSOR_ADDR : Natural := 16#800#;
  constant c_ADDR_MASK_DBE_PROTO_TOP_FFT_PROCESSOR : Natural := 16#1fe0#;
  constant c_DBE_PROTO_TOP_FFT_PROCESSOR_SIZE : Natural := 32;
  constant c_DBE_PROTO_TOP_NCI_PROCESSOR_ADDR : Natural := 16#840#;
  constant c_ADDR_MASK_DBE_PROTO_TOP_NCI_PROCESSOR : Natural := 16#1fc0#;
  constant c_DBE_PROTO_TOP_NCI_PROCESSOR_SIZE : Natural := 64;
  constant c_DBE_PROTO_TOP_FPGA_VER_ADDR : Natural := 16#1000#;
  constant c_ADDR_MASK_DBE_PROTO_TOP_FPGA_VER : Natural := 16#1800#;
  constant c_DBE_PROTO_TOP_FPGA_VER_SIZE : Natural := 2048;
end package dbe_proto_top_cheby_1_0_consts_pkg;
