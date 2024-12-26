// (C) 2001-2023 Intel Corporation. All rights reserved.
// Your use of Intel Corporation's design tools, logic functions and other 
// software and tools, and its AMPP partner logic functions, and any output 
// files from any of the foregoing (including device programming or simulation 
// files), and any associated documentation or information are expressly subject 
// to the terms and conditions of the Intel Program License Subscription 
// Agreement, Intel FPGA IP License Agreement, or other applicable 
// license agreement, including, without limitation, that your use is for the 
// sole purpose of programming logic devices manufactured by Intel and sold by 
// Intel or its authorized distributors.  Please refer to the applicable 
// agreement for further details.


`timescale 1 ns / 1 ns
module altera_s10_user_rst_clkgate (
	output logic ninit_done
);

	localparam USER_RESET_DELAY = 0;
	
	initial begin
		#0 ninit_done = 1;
		#1 ninit_done = 0;
	end
					
	
endmodule
`ifdef QUESTA_INTEL_OEM
`pragma questa_oem_00 "cIkW1e1yn70pv3rzQcdW84yfC0pUHFaLhwIH7SIVLXL5JtzslqfIJyQ1VCqJYjwxWaa533dobUL5YFoQlZ+syNEV9FhvuzCwjOzcAZRkgeKmmJLciMW+fuHJvbcY0bLTKS8mes2f+sx0ZrCFx2CG/0my6fSnGKpsiW4NJQAAvAP3eijwHoLwTw8uETVIp23JiKkSUWXcDq7KsrWkEH25zJvkku+qk9+PQLpI/0FRiHvvvbFqSKkdmyLjJVLtcEwJY8le6x+yvRQ9AnBDV6Cfu1IkkJtUieyHwkeuqdKpPDa0Z+NhvLq7IiuMM2RlFuxpiGaA0HxMk+BCHyoGMgH5oAaPjPyeG/oCDmgKQCeW3KHmq4sUfrxgl77EtESifJpyOZii6g7rACj+JVQgcOyjA2BXrt2WGH14NWDrls1lsG9Rru20qBBusX/gVfiGVpTg+98OIztLbU4+z7vJB9GP1Aavs3O1zHZSJ5m3gUkAieRgmAZglVUft0gChsitFczp80OzNdd5l5se307fMedPS0GOm8iioNMNauaQOB6a5NOiYdtk80W1XGxpwpfwZaljZqUBt3J8a+4ENMkoZ9uOuZPXiicqRylT1Sx23mmvXDqxRqkICBcbs8lpMa3kwnciR8v5+b6pabSp8epE0DVFudAtQ4wCC/OiL4PcvbQgKA0TbU+H+lk75VYI5IYyzp+MzKXL8Wx8w5US/CRHQVYn1xoXgpRmGdBXxXWRzldqmWm5KOAPxKlxkcJMdYRezE3Zh1UnKy1tC9hBv0L4/IpasjNB0i25QTwTzE0fS4uXw3z6i6e2qm4JvYcyTTJpU4S7FnKBbtO1pKu+S4xQ5qv6o3Z42SI5K4N4zSiLpaDfF38kDTu+AwAvFLsnvvjfn/SoE/WH3Nh1vL54o4wKkB7x+UZH4Ixl1Fw3P+in9UDSK6E+Q7sdJRl6u86pQd+Rn87xD8rOjPrGSormRZb12kCOW1rEDdSL5g4qCuwqHlRhE/ZBRxHobSGwkEI6e5oSg8p7"
`endif