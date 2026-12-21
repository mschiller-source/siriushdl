#--------------------------------------------------------------------------------
#--
#-- Unit name:  cocotb_dbe_proto_top_1_0
#-- Created by: Matthew Schiller
#-- Description: CoCoTB Testbench for dbe proto_top level
#
#--------------------------------------------------------------------------------
#--Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
#-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
#--------------------------------------------------------------------------------
import typing
import cocotb
from vcst.utils import set_top_level
from sirius_python.sirius_hdl_coco_helpers_1_0 import parameterize_test, output_file_path
from cocotb.triggers import FallingEdge, RisingEdge,Timer,First,with_timeout
from cocotb.clock import Clock
from cocotbext.axi import AxiStreamBus,AxiBus,AxiLiteBus, AxiLiteMaster,AxiMaster,AxiRam,AxiStreamSource
import numpy as np
import math
import sirius_python.jesd_mode30_bfm_1_0 as jesd_bfm
from decimal import Decimal
from dataclasses import dataclass
import sys
import copy
from sirius_python.sirius_hdl_coco_helpers_1_0 import reset_dut, read_axi_int,write_axi_int,release_axi_reset,read_axif_bank,write_axif_bank,verify_fpga_version,set_input_processor_settings,send_start_input_proc_cmd,gen_jesd_data,jesd_check_params,enable_jesd,start_AXIS_MM_capture,set_nci_settings,get_nci_aximm_data,read_file_ddr,save_data
import logging
from sirius_mmap import dbe_proto_top_consts as dbe_mm
from scipy.io import loadmat
from sirius_python.math_fft_engine_1_0 import twiddle_gen,pfft,twiddle_file_dir
from sirius_python.math_round_sat_1_0 import roundsat
import sirius_python.dsp_nci_spec_analyzer_1_0 as dsp_nci

def print_header(header):
    print(f"Stream Number 0x{header[0]:0>8X}")
    print(f"Epoch Second 0x{header[1]:0>8X}")
    print(f"Sample Count 0x{header[3]:0>8X}{header[2]:0>8X}")
    ChNumI = np.mod(header[4],256)
    TxID0 = np.mod(header[4]//256,256)
    ChNumQ = np.mod(header[4]//65536,256)
    TxID1 = np.mod(header[4]//(2**24),256)
    print(f"ChNumI {ChNumI} TxID0 {TxID0} ChNumQ {ChNumQ} TxID1 {TxID1}")
    samples_per_packet = np.mod(header[5],2**30)
    jesd_link_valid = np.mod(header[5]//(2**30),2)
    channel_change_flag = header[5]//(2**31)
    print(f"jesd_link_valid {jesd_link_valid} channel_change_flag {channel_change_flag} Samples Per packet {samples_per_packet}")

def read_ddr_data_header(filename,offset=0):
    data=np.fromfile(filename,dtype=np.uint32)
    header_found = 0
    first_header = data[0:16]
    if offset<0:
        print('Searching for header')
        for offset in range(0,2000):
            first_header = data[offset:offset+16]
            if first_header[0]//256==0xDEADBE and (np.mod(first_header[5],2**30))==5120:
                header_found = 1
                break
    else:
        first_header = data[offset:offset+16]
        if first_header[0]//256==0xDEADBE and (np.mod(first_header[5],2**30))==5120:
            header_found = 1      
    assert header_found==1
    print(f'read_ddr_data_iq: Read Complete.... Parsing from offset {offset}')
    print_header(first_header)
    return first_header

async def readmem(axil_master,dut):
    await Timer(time=Decimal(value=250), unit="us")
    dut._log.info(f"Begin Reading I/Q DDR")
    dut._log.info(f"Reading I DDR")
    await read_file_ddr(axil_master,dut,0,256,output_file_path("testI.bin"))
    dut._log.info(f"Parse I DDR")
    fhIdata=read_ddr_data_header(output_file_path("testI.bin"))
    dut._log.info(f"Wait to Read Q DDR")
    await Timer(time=Decimal(value=50), unit="us")
    dut._log.info(f"Read Q DDR")
    await read_file_ddr(axil_master,dut,1,256,output_file_path("testQ.bin"))
    dut._log.info(f"Parse Q DDR")
    fhQdata=read_ddr_data_header(output_file_path("testQ.bin"))
    dut._log.info(f"Done Parsing I/Q")






async def dbe_top_test(dut):
    dut.i_lane_lock_to_ref.value=65535
    dut.i_lane_lock_to_data.value=65535
    dut.i_j204_phy_data_ready.value=0
    dut.i_sys_ref.value=0
    dut.i_fast_aximm_clk.value=0
    dut.i_data_from_phyA.value=0
    dut.i_data_from_phyB.value=0
    dut.i_data_from_phyA_valid.value=0
    dut.i_data_from_phyB_valid.value=0


    axil_master = AxiLiteMaster(AxiLiteBus.from_prefix(entity=dut, prefix="aximml"),
                                dut.aximm_clk,
                                dut.i_aximm_reset)
    
    #axif_master = AxiMaster(AxiBus.from_prefix(dut, "aximmf"), dut.aximm_clk, dut.uut.i_aximm_reset)
    ddra_mem = AxiRam(bus=AxiBus.from_prefix(dut,"ddra"),clock=dut.ddra_clock,reset=dut.uut.i_ddra_reset,size=2**33)
    axil_master.write_if.log.setLevel(logging.WARNING) # type: ignore
    axil_master.read_if.log.setLevel(logging.WARNING) # type: ignore
    ddra_mem.write_if.log.setLevel(logging.WARNING) # type: ignore
    ddra_mem.read_if.log.setLevel(logging.WARNING) # type: ignore
    
    cocotb.start_soon(reset_dut(resetsig=dut.i_aximm_reset,clksig=dut.aximm_clk_delay, duration_ns=1000))
    cocotb.start_soon(reset_dut(resetsig=dut.i_ddra_reset,clksig=dut.ddra_clock, duration_ns=2000))
    await FallingEdge(dut.i_ddra_reset)
    await Timer(time=Decimal(value=1500), unit="ns")
    

    # some blocks have their own reset which we probably should release
    dut._log.info(f"Releasing DC Resets")
    await release_axi_reset(axil_master,dbe_mm.ADDR_DBE_PROTO_TOP_DATACOLLECTOR+dbe_mm.ADDR_AXIMM_DATACOLLECTOR_DDR_DATACOLLECTOR_RESET,dut)
    dut._log.info(f"Releasing NCI Resets")
    await release_axi_reset(axil_master,dbe_mm.ADDR_DBE_PROTO_TOP_NCI_PROCESSOR+dbe_mm.ADDR_DSP_NCI_SPEC_ANALYZER_NCI_DATA_FIFO+dbe_mm.ADDR_AXIMM_FIFO_FPGA_TO_SW_INPUTRESET,dut)
    # the fifo flags has a reset bit in bit 31, release it.
    await write_axi_int(axil_master,dbe_mm.ADDR_DBE_PROTO_TOP_FFT_PROCESSOR+dbe_mm.ADDR_MATH_CASPER_WB_FFT_DBE_AXI_FFTRESET,0x80000000)
    dut._log.info(f"Releasing FFT Resets")
    await release_axi_reset(axil_master,dbe_mm.ADDR_DBE_PROTO_TOP_FFT_PROCESSOR+dbe_mm.ADDR_MATH_CASPER_WB_FFT_DBE_AXI_FFTRESET,dut)
    dut._log.info(f"Releasing Input Processor Resets")
    await release_axi_reset(axil_master,dbe_mm.ADDR_DBE_PROTO_TOP_DBE_INPUT_PROCESSOR+dbe_mm.ADDR_DBE_INPUT_PROCESSOR_DBEINPUTRESETGEN,dut)    
    dut._log.info(f"Clock Counts Resets")
    await release_axi_reset(axil_master,dbe_mm.ADDR_DBE_PROTO_TOP_CLOCKCHECK+dbe_mm.ADDR_CLOCK_CHECKER_CLKCNTRESET,dut)    
    dut.i_j204_phy_data_ready.value=1
    # Verify FPGA Versions
    await verify_fpga_version(axil_master,dut)
    
    # Configure Scale Schedule in FFT
    await write_axi_int(axil_master,dbe_mm.ADDR_DBE_PROTO_TOP_FFT_PROCESSOR+dbe_mm.ADDR_MATH_CASPER_WB_FFT_DBE_AXI_SCALESCHED,0x0000AAF)

    # start sending data to jesd
    ffts_to_capture=32
    nci_size = 32
    fftsize=8192
    testlength = (ffts_to_capture+40)*fftsize
    params = jesd_check_params(testlength=testlength,checks=20)
    dut._log.info(f"Generating ADC data")
    adc_data_to_transmit: int = params.adc_samples_to_transmit
    d_indices = np.arange(0,adc_data_to_transmit)
    # Generate a near full scale CW
    rng = np.random.default_rng(20250110) # fixed seed: every run sends the same data
    adc_data = np.round(500*np.exp(1.0j * 2*np.pi * d_indices*(200e6/8e9)) + rng.normal(0.0,2,adc_data_to_transmit) + 1j*rng.normal(0.0,2,adc_data_to_transmit))
    dut._log.info(f"Starting JESD Data Gen")
    for input_proc_idx in range(2):
        dut._log.info(f"Starting Input proc PPSsync {input_proc_idx}")
        await send_start_input_proc_cmd(axil_master,dut,False,input_proc_idx,input_proc_idx,True,False,0)

    jesd_axis_fft_in = cocotb.start_soon(coro=save_data(dut,dut.dsp_clk,dut.uut.dbe_proto_inst.fft_in_data,dut.uut.dbe_proto_inst.fft_in_tvalid,dut.uut.dbe_proto_inst.fft_in_tready,dut.uut.dbe_proto_inst.fft_in_tstart,0,2*fftsize*ffts_to_capture,output_file_path("fft_in.mat"),'fft_in',dut.uut.dbe_proto_inst.c_sample_width.value,dut.uut.dbe_proto_inst.c_output_samples_wide.value*2))
    jesd_axis_fft_out = cocotb.start_soon(coro=save_data(dut,dut.dsp_clk,dut.uut.dbe_proto_inst.fft_out_data,dut.uut.dbe_proto_inst.fft_out_tvalid,dut.uut.dbe_proto_inst.fft_out_tready,dut.uut.dbe_proto_inst.fft_out_tstart,1,2*fftsize*ffts_to_capture,output_file_path("fft_out.mat"),'fft_out',dut.uut.dbe_proto_inst.c_fftout_sample_width.value,dut.uut.dbe_proto_inst.c_output_samples_wide.value*2))

    gendata_ssA = cocotb.start_soon(coro=gen_jesd_data(adc_data=np.real(adc_data),params=params,
                                                    sig_data_from_phy=dut.i_data_from_phyA,
                                                    sig_data_from_phy_valid=dut.i_data_from_phyA_valid,
                                                    sig_sys_ref=dut.i_sys_ref,dut_phy_clk=dut.j204_phy_clk,
                                                    dut_phy_reset=dut.o_j204_phy_reset))
    gendata_ssB = cocotb.start_soon(coro=gen_jesd_data(adc_data=np.imag(adc_data),params=params,
                                                    sig_data_from_phy=dut.i_data_from_phyB,
                                                    sig_data_from_phy_valid=dut.i_data_from_phyB_valid,
                                                    sig_sys_ref=dut.i_sys_ref,dut_phy_clk=dut.j204_phy_clk,
                                                    dut_phy_reset=dut.o_j204_phy_reset))
    

    # Configure the Input Processor
    dut._log.info(f"Waiting for Falling edge PPS to Send Input Processor Settings")
    await FallingEdge(dut.uut.pps_simulated)
    await set_input_processor_settings(axil_master,dut,[3],2,5000)
    dut._log.info(f"Waiting for bottom of the second")

    await Timer(time=Decimal(value=500), unit="us")
    # select the JESD input port
    await write_axi_int(axil_master,dbe_mm.ADDR_DBE_PROTO_TOP_DATACOLLECTOR+dbe_mm.ADDR_AXIMM_DATACOLLECTOR_DDR_MUXCTRL_AXIENABLE,1)
    
    dut._log.info(f"Enabling JESD A")
    await enable_jesd(axil_master,dut,dbe_mm.ADDR_DBE_PROTO_TOP_JESD_MODE30A,0,2,0)
    dut._log.info(f"Enabling JESD B")
    await enable_jesd(axil_master,dut,dbe_mm.ADDR_DBE_PROTO_TOP_JESD_MODE30B,0,2,0)



    await start_AXIS_MM_capture(axil_master,dut,0,2**20,0)
    await start_AXIS_MM_capture(axil_master,dut,1,2**20,0)
    nci_offset = 5
    nci_func = 1
    await set_nci_settings(axil_master,dut,dbe_mm.ADDR_DBE_PROTO_TOP_NCI_PROCESSOR,nci_offset,nci_func,False,True,nci_size)
    for input_proc_idx in range(2):
        dut._log.info(f"Starting Input proc{input_proc_idx}")
        await send_start_input_proc_cmd(axil_master,dut,True,input_proc_idx,input_proc_idx,False,True,0)
    dut._log.info(f"Wait for input processor to actually start")
    await FallingEdge(dut.uut.pps_simulated)
    #dut._log.info(f"Waiting to End Proc")

    read_ddr = cocotb.start_soon(coro=readmem(axil_master,dut))
    ncifile_path =  output_file_path("nci_aximm.mat")
    if nci_size<=ffts_to_capture:
        read_nci = cocotb.start_soon(get_nci_aximm_data(axil_master,dut,dbe_mm.ADDR_DBE_PROTO_TOP_NCI_PROCESSOR,fftsize,2000,ncifile_path))

    await read_ddr
    await jesd_axis_fft_in
    await jesd_axis_fft_out
    inputdataobj=loadmat(output_file_path("fft_in.mat"))
    vhdldataobj=loadmat(output_file_path("fft_out.mat"))
    input_data=inputdataobj['fft_in'][0].astype(np.float64)
    vhdl_data=vhdldataobj['fft_out'][0].astype(np.float64)
    input_datasigned = np.where(input_data>=2048,input_data-4096,input_data)
    vhdl_datasigned = np.where(vhdl_data>=131072,vhdl_data-262144,vhdl_data)
    vhdl_cdata = vhdl_datasigned[1::2] + 1j*vhdl_datasigned[0::2]
    cdata = input_datasigned[1::2] + 1j*input_datasigned[0::2]
    dut._log.info("Checking FFT Input/Output: Files loaded")
    scale_sched = 0x00000AAF
    g_fftsize_log2 = 13
    g_twiddle_width = 18
    g_do_rounding = 1
    g_do_saturation = 1
    g_bits_to_round_off = np.zeros(g_fftsize_log2)
    g_output_width = 18 * np.ones(g_fftsize_log2)
    for bit_idx in range(0,g_fftsize_log2):
        bit = (scale_sched >> bit_idx) & 1
        if bit==1:
            g_bits_to_round_off[bit_idx]=1
        else:
            g_bits_to_round_off[bit_idx]=0
    expected_cdata0,stagedebug=pfft(cdata,g_fftsize_log2,g_twiddle_width,g_do_rounding,g_do_saturation,g_output_width,g_bits_to_round_off,1,0,1,False,twiddle_file_dir())
    # The FFT puts out its cells in natural order with DC in the middle (g_bitrevoutput and g_use_fftshift)
    expected_cdata = np.fft.fftshift(expected_cdata0[:,0].reshape(-1,fftsize),axes=1).reshape(-1)

    dut._log.info("Comparison Data Created")

    if np.array_equal(expected_cdata,vhdl_cdata):
        dut._log.info("VHDL Matched Python FFT Data!")
        dut._log.info("FFT Test Passed!")
        if nci_size<=ffts_to_capture:
            # Only the spectrum is left to read, one word at a time
            dut.i_fast_aximm_clk.value=1
            await read_nci
            ncidataobject=loadmat(ncifile_path)
            nci_data=ncidataobject['nci_data']
            python_data = dsp_nci.dsp_nci_spec_analyzer_1_0_fp(vhdl_cdata,nci_func,nci_size,fftsize,8,24,nci_offset/256)
            diffdata = np.round(python_data*256) - nci_data
            max_diff_abs = np.amax(np.abs(diffdata))
            if max_diff_abs<4:
                dut._log.info(f"Diff={max_diff_abs} VHDL and Python agree to +/- 4!")
                dut._log.info("NCI Test Passed!")
                cocotb.pass_test("FFT Data as expected, NCI Test Passed")
            else:
                dut._log.info(f"Diff={max_diff_abs} NCI Test Failed")
                raise AssertionError("NCI Test Failure")
        else:
            dut._log.info("FFT Test passed NCI test Skipped")
            cocotb.pass_test("FFT Data as expected, NCI Test skipped")
        
    else:
        print("FFT Data Did not match!")
        raise AssertionError("FFT Data Match Failure")
    

parameterize_test(dbe_top_test,"Basic_Streaming")
set_top_level(top_level="dbe_proto_top_intel_demo_cocotb_1_0", top_level_type="entity", top_level_library="siriushdl")


