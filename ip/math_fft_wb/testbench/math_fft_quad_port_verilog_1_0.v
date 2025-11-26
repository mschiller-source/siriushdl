// (C) 2001-2025 Altera Corporation. All rights reserved.
// Your use of Altera Corporation's design tools, logic functions and other 
// software and tools, and its AMPP partner logic functions, and any output 
// files from any of the foregoing (including device programming or simulation 
// files), and any associated documentation or information are expressly subject 
// to the terms and conditions of the Altera Program License Subscription 
// Agreement, Altera IP License Agreement, or other applicable 
// license agreement, including, without limitation, that your use is for the 
// sole purpose of programming logic devices manufactured by Altera and sold by 
// Altera or its authorized distributors.  Please refer to the applicable 
// agreement for further details.



// synopsys translate_off
`timescale 1 ps / 1 ps
// synopsys translate_on

module  math_fft_quad_port_verilog_1_0  (
    clock,
    data_a,
    data_b,
    read_address_a,
    read_address_b,
    wren_a,
    wren_b,
    write_address_a,
    write_address_b,
    q_a,
    q_b);
    parameter g_addr_width = 13;
    parameter g_data_width = 64;
    input    clock;
    input  [g_data_width-1:0]  data_a;
    input  [g_data_width-1:0]  data_b;
    input  [g_addr_width-1:0]  read_address_a;
    input  [g_addr_width-1:0]  read_address_b;
    input    wren_a;
    input    wren_b;
    input  [g_addr_width-1:0]  write_address_a;
    input  [g_addr_width-1:0]  write_address_b;
    output [g_data_width-1:0]  q_a;
    output [g_data_width-1:0]  q_b;



    altera_syncram_derived #(
        .width_a(g_data_width),
        .widthad_a(g_addr_width),
        .widthad2_a(g_addr_width),
        .numwords_a(2**g_addr_width),
        .outdata_reg_a("CLOCK0"),
        .address_aclr_a("NONE"),
        .outdata_aclr_a("NONE"),
        .width_byteena_a(1),
        .width_b(g_data_width),
        .widthad_b(g_addr_width),
        .widthad2_b(g_addr_width),
        .numwords_b(2**g_addr_width),
        //.rdcontrol_reg_b(rdcontrol_reg_b),
        .address_reg_b("CLOCK0"),
        .outdata_reg_b("CLOCK0"),
        .outdata_aclr_b("NONE"),
        .indata_reg_b("CLOCK0"),
        //.byteena_reg_b(byteena_reg_b),
        .address_aclr_b("NONE"),
        .width_byteena_b(1),
        .clock_enable_input_a("BYPASS"),
        .clock_enable_output_a("BYPASS"),
        .clock_enable_input_b("BYPASS"),
        .clock_enable_output_b("BYPASS"),
        //.clock_enable_core_a(clock_enable_core_a),
        //.clock_enable_core_b(clock_enable_core_b),
        //.enable_ecc(enable_ecc),
        //.width_eccstatus(width_eccstatus),
        //.ecc_pipeline_stage_enabled(ecc_pipeline_stage_enabled),
        .outdata_sclr_a("NONE"),
        .outdata_sclr_b("NONE"),
        //.enable_ecc_encoder_bypass(enable_ecc_encoder_bypass),
        //.enable_coherent_read(enable_coherent_read),
        .enable_force_to_zero("FALSE"),
        //.width_eccencparity(width_eccencparity),
        .operation_mode("QUAD_PORT"),
        //.optimization_option(optimization_option),
        //.byte_size(byte_size),
        //.ram_block_type(ram_block_type),
        //.init_file(init_file),
        //.init_file_layout(init_file_layout),
        //.maximum_depth(maximum_depth),
        .intended_device_family("Agilex 7"),
        //.lpm_hint(lpm_hint),
        .lpm_type("altera_syncram"),
        //.implement_in_les(implement_in_les),
        .power_up_uninitialized("FALSE"),
        .read_during_write_mode_port_a("DONT_CARE"),
        .read_during_write_mode_port_b("DONT_CARE"),
        .read_during_write_mode_mixed_ports("DONT_CARE")
        //.family_c10gx(family_c10gx),
        //.family_arria10(family_arria10),
        //.family_stratix10(family_stratix10),
        //.i_read_during_write_mode_port_a(i_read_during_write_mode_port_a),
        //.i_read_during_write_mode_port_b(i_read_during_write_mode_port_b),
        //.sim_show_memory_data_in_port_b_layout(sim_show_memory_data_in_port_b_layout),
        //.enable_non_corrupted_behav(enable_non_corrupted_behav),
        //.enable_input_x_prop(enable_input_x_prop),
        //.enable_vcs_sqp_be_rdw(enable_vcs_sqp_be_rdw),
        //.is_lutram(is_lutram),
        //.is_bidir_and_wrcontrol_addb_clk0(is_bidir_and_wrcontrol_addb_clk0),
        //.is_bidir_and_wrcontrol_addb_clk1(is_bidir_and_wrcontrol_addb_clk1),
        //.dual_port_addreg_b_clk0(dual_port_addreg_b_clk0),
        //.dual_port_addreg_b_clk1(dual_port_addreg_b_clk1),
        //.i_byte_size_tmp(i_byte_size_tmp),
        //.i_lutram_read(i_lutram_read),
        //.enable_mem_data_b_reading(enable_mem_data_b_reading),
        //.wrcontrol_wraddress_reg_b(wrcontrol_wraddress_reg_b),
        //.is_write_on_positive_edge(is_write_on_positive_edge),
        //.lutram_single_port_fast_read(lutram_single_port_fast_read),
        //.lutram_dual_port_fast_read(lutram_dual_port_fast_read),
        //.block_ram_output_unreg(block_ram_output_unreg),
        //.s3_address_aclr_b(s3_address_aclr_b),
        //.is_rom(is_rom),
        //.is_sqp(is_sqp),
        //.i_address_aclr_family_b(i_address_aclr_family_b),
        //.rdw_dont_care_is_x(rdw_dont_care_is_x),
        //.lutram_dont_care_give_x(lutram_dont_care_give_x)
    ) altera_syncram_component (
        .wren_a(wren_a),
        .wren_b(wren_b),
        .rden_a(1'b1),
        .rden_b(1'b1),
        .data_a(data_a),
        .data_b(data_b),
        .address_a(write_address_a),
        .address_b(write_address_b),
        .clock0(clock),
        .clock1(1'b1),
        .clocken0(1'b1),
        .clocken1(1'b1),
        .clocken2(1'b1),
        .clocken3(1'b1),
        .aclr0(1'b0),
        .aclr1(1'b0),
        .byteena_a(1'b1),
        .byteena_b(1'b1),
        .addressstall_a(1'b0),
        .addressstall_b(1'b0),
        .q_a(q_a),
        .q_b(q_b),
        .eccstatus(),
        .address2_a(read_address_a),
        .address2_b(read_address_b),
        .eccencparity(1'b0),
        .eccencbypass(8'b0),
        .sclr(1'b0)
    );



endmodule


