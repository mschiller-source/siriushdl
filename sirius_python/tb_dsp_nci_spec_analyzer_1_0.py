#--------------------------------------------------------------------------------
#--
#-- Unit name:  tb_dsp_nci_spec_analyzer.py
#-- Created by: Matthew Schiller
#-- Description: Vunit Testbench for nci spec analyzer
#
#--------------------------------------------------------------------------------
#--Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
#-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
#--------------------------------------------------------------------------------
from vunit import VUnit
import numpy as np
import sys
import os
from pathlib import Path
from scipy.io import savemat
#dir_path = os.path.dirname(os.path.realpath(__file__))
#print(dir_path)
#path_to_siriushdl_ip = os.path.join(dir_path,"../../../")
#sys.path.append(path_to_siriushdl_ip)

#from sirius_python.math_log10_1_0 import math_log10_fp as math_log10;
#from sirius_python.math_round_sat_1_0 import roundsat as roundsat;
#from sirius_python.dsp_nci_spec_analyzer_1_0 import dsp_nci_spec_analyzer_1_0_fp as nci_spec;

import sirius_python.math_round_sat_1_0 as math_rs
import sirius_python.dsp_nci_spec_analyzer_1_0 as dsp_nci
from scipy.fft import fftshift
from scipy.fft import fft

def make_nci_preconfig(fft_size,data_bit_width,func_to_test,frames_per_output,offset_db,use_aximm,use_axis):
    """
    Return a precheck function that will generate input data.
    """

    def pre_config(output_path):
        d_indices = np.arange(0,2*frames_per_output*(fft_size))
        # Generate a full scale cw with 12-bits
        data = 500*np.exp(1.0j * 2*np.pi * d_indices*(-2e9/7e9))
        noise = np.random.normal(0, 256, size=(data.shape[0]))
        data = data + noise
        data = np.reshape(data,(-1,fft_size))
        data = fftshift(fft(data))
        data = np.reshape(data,-1)
        data = math_rs.roundsat(data/(fft_size/32),1,data_bit_width,0,1,1,1)
        output_file = Path(output_path) / f"input_data.txt"
        f = open(output_file,'w')
        header = np.zeros(8,dtype=np.uint32)
        header[0] = fft_size
        header[1] = data_bit_width
        header[2] = data.size
        header[7] = 2122219905 #0x7E7E8181
        np.savetxt(f,header,fmt='%u')
        data_to_write = np.zeros(2*data.size,dtype=np.int32)
        data_to_write[0::2] = np.real(data)
        data_to_write[1::2] = np.imag(data)
        
        np.savetxt(f,data_to_write,fmt='%d')
        f.close()
        output_file = Path(output_path) / f"input_regs.txt"
        f = open(output_file,'w')
        header = np.zeros(8,dtype=np.int32)
        header[0] = func_to_test
        header[1] = frames_per_output
        header[2] = offset_db*256
        header[3] = use_aximm
        header[4] = use_axis
        header[7] = 2129510127  #0x7EEDBEEF 
        np.savetxt(f,header,fmt='%d')
        f.close()       
        return True
    return pre_config

def make_nci_postcheck(fft_size,data_bit_width,func_to_test,frames_per_output,offset_db,use_aximm,use_axis):
    """
    Return a precheck function that will generate input data and a "register" file
    """
    
    def post_check(output_path):
        c_output_fractional_bits = 8
        c_output_integer_bits = 24
        # Read the data created by the pre_config script
        input_file = Path(output_path) / f"input_data.txt"
        input_data = np.loadtxt(input_file,dtype="int")
        header = input_data[0:8:1]    
        input_cdata = input_data[8:input_data.size:2]+1j*input_data[9:input_data.size:2]
        if header[0] != (fft_size):
            print("Bad Header in input data")
            return False
        if header[1] != (data_bit_width):
            print("Input Data width mismatch")
            return False
        if header[2] != input_cdata.size:
            print("Input Data size mismatch")
            return False  
        if header[7] != 2122219905:
            print("Input Data Magic Word Mismatch")
            return False
        
        # Read the stage data files (if they exist)
        #stage_data = np.zeros((input_cdata.size,g_fftsize_log2+1),dtype=np.complex128)
        #for stageidx in range(0,g_fftsize_log2+1):
            #stage_file = Path(output_path) / f"stage_data{stageidx}.txt"
            #data = np.loadtxt(stage_file,dtype="int32")
            #stage_cdata = data[0:data.size:2]+1j*data[1:data.size:2]
            #stage_data[:,stageidx] = stage_cdata
        python_data = dsp_nci.dsp_nci_spec_analyzer_1_0_fp(input_cdata,func_to_test,frames_per_output,fft_size,8,24,offset_db);
        if use_axis==1:
            output_file = Path(output_path) / f"output_data_axis.txt"
            data = np.loadtxt(output_file,dtype="int32")
            print("Post check: %s" % str(output_file))
            vhdl_flags = data[0:data.size:2] # grab the flags which are the alternate words starting with the 0th word
            vhdl_data = data[1:data.size:2] # grab the data word which is other words.
            vhdl_data = np.reshape(vhdl_data,(-1,fft_size))
            if python_data.shape != vhdl_data.shape:
                print("NCI Post check: Unexpected Data length")
                return False


            file_path = Path(output_path) / f"matdata_debug_axis.mat"
            matdict = {}
            matdict['python_data'] = python_data
            matdict['vhdl_data'] = vhdl_data
            matdict['vhdl_flags'] = vhdl_flags
            matdict['input_data'] = input_cdata
            matdict['func_to_test'] = func_to_test
            matdict['frames_per_output'] = frames_per_output
            matdict['fft_size'] = fft_size
            matdict['c_output_fractional_bits'] = c_output_fractional_bits
            matdict['c_output_integer_bits'] = c_output_integer_bits
            matdict['offset_db'] = offset_db

            savemat(file_path, matdict)
        if use_aximm==1:
            output_file = Path(output_path) / f"output_data_aximm.txt"
            data = np.loadtxt(output_file,dtype="int32")
            print("Post check: %s" % str(output_file))
            vhdl_data = np.reshape(data,(-1,fft_size))
            if python_data.shape != vhdl_data.shape:
                print("NCI Post check: Unexpected Data length")
                return False


            file_path = Path(output_path) / f"matdata_debug_aximm.mat"
            matdict = {}
            matdict['python_data'] = python_data
            matdict['vhdl_data'] = vhdl_data
            matdict['vhdl_flags'] = vhdl_flags
            matdict['input_data'] = input_cdata
            matdict['func_to_test'] = func_to_test
            matdict['frames_per_output'] = frames_per_output
            matdict['fft_size'] = fft_size
            matdict['c_output_fractional_bits'] = c_output_fractional_bits
            matdict['c_output_integer_bits'] = c_output_integer_bits
            matdict['offset_db'] = offset_db

            savemat(file_path, matdict)            

        # we don't expect a perfect match, so we'll subtract python_data-vhdl_data
        diffdata = np.round(python_data*256) - vhdl_data
        max_diff_abs = np.amax(np.abs(diffdata))
        if max_diff_abs<4:
            print(f"Diff={max_diff_abs} VHDL and Python agree to +/- 4!")
            print("Test Passed!")
            return True
        else:
            print(f"Diff={max_diff_abs} Test Failed")
            return False
        

    return post_check

def tb_dsp_nci_spec_analyzer_1_0_setup(ui,do_quick_test):
  testbench=ui.test_bench("tb_dsp_nci_spec_analyzer_1_0")
  #testbench.set_attribute(".noquestafree","true")  # these tests for have issues in free questa, so only run them in other tools
  #testbench.set_attribute(".licquestaonly","true")
  fftsize=1024
  data_bit_width=18
  frames_per_output=8


  func_to_testV=[0,1,2,3]
  offset_dbV=[-16.25,16.25]
  enable_patternV=[0,1,2,3,4]
  poll_rateV = [1, 100]
  wb_factorV = [1,16]
  use_aximm=1
  use_axis=1
  if do_quick_test==1:
    # in quick test we just do a couple of hard coded configs we only change one factor and a time
    g_wb_factor=1
    func_to_test=1
    offset_db=-16.25
    enable_pattern=0
    axis_wait_pattern=0
    aximm_poll_rate=1
    func_to_testV=[0,2,3]
    offset_dbV=[-16.25,16.25]
    enable_patternV=[1,2,3,4]
    poll_rateV = [1, 100]
    wb_factorV = [1,16]

    for aximm_poll_rate in poll_rateV:
      testbench.add_config(
        pre_config=make_nci_preconfig(fftsize,data_bit_width,func_to_test,frames_per_output,offset_db,use_aximm,use_axis),
        post_check=make_nci_postcheck(fftsize,data_bit_width,func_to_test,frames_per_output,offset_db,use_aximm,use_axis),
        name=f"nci_functest{func_to_test}_fftsize{fftsize}_dw{data_bit_width}_frames{frames_per_output}_offset{offset_db}_useaximm{use_aximm}_use_axis{use_axis}_genablepat{enable_pattern}_gaxiswait{axis_wait_pattern}_aximmpoll{aximm_poll_rate}_wbfact{g_wb_factor}",
        generics=dict(g_enable_pattern=enable_pattern,g_axis_wait_pattern=axis_wait_pattern,g_aximm_poll_rate=aximm_poll_rate,g_wb_factor=g_wb_factor,g_in_dat_w=data_bit_width))
    aximm_poll_rate=2
    for axis_wait_pattern in enable_patternV:
      testbench.add_config(
        pre_config=make_nci_preconfig(fftsize,data_bit_width,func_to_test,frames_per_output,offset_db,use_aximm,use_axis),
        post_check=make_nci_postcheck(fftsize,data_bit_width,func_to_test,frames_per_output,offset_db,use_aximm,use_axis),
        name=f"nci_functest{func_to_test}_fftsize{fftsize}_dw{data_bit_width}_frames{frames_per_output}_offset{offset_db}_useaximm{use_aximm}_use_axis{use_axis}_genablepat{enable_pattern}_gaxiswait{axis_wait_pattern}_aximmpoll{aximm_poll_rate}_wbfact{g_wb_factor}",
        generics=dict(g_enable_pattern=enable_pattern,g_axis_wait_pattern=axis_wait_pattern,g_aximm_poll_rate=aximm_poll_rate,g_wb_factor=g_wb_factor,g_in_dat_w=data_bit_width))
    axis_wait_pattern=0
    for enable_pattern in enable_patternV:
      testbench.add_config(
        pre_config=make_nci_preconfig(fftsize,data_bit_width,func_to_test,frames_per_output,offset_db,use_aximm,use_axis),
        post_check=make_nci_postcheck(fftsize,data_bit_width,func_to_test,frames_per_output,offset_db,use_aximm,use_axis),
        name=f"nci_functest{func_to_test}_fftsize{fftsize}_dw{data_bit_width}_frames{frames_per_output}_offset{offset_db}_useaximm{use_aximm}_use_axis{use_axis}_genablepat{enable_pattern}_gaxiswait{axis_wait_pattern}_aximmpoll{aximm_poll_rate}_wbfact{g_wb_factor}",
        generics=dict(g_enable_pattern=enable_pattern,g_axis_wait_pattern=axis_wait_pattern,g_aximm_poll_rate=aximm_poll_rate,g_wb_factor=g_wb_factor,g_in_dat_w=data_bit_width))
    enable_pattern=0
    offset_db=16.5
    testbench.add_config(
      pre_config=make_nci_preconfig(fftsize,data_bit_width,func_to_test,frames_per_output,offset_db,use_aximm,use_axis),
      post_check=make_nci_postcheck(fftsize,data_bit_width,func_to_test,frames_per_output,offset_db,use_aximm,use_axis),
      name=f"nci_functest{func_to_test}_fftsize{fftsize}_dw{data_bit_width}_frames{frames_per_output}_offset{offset_db}_useaximm{use_aximm}_use_axis{use_axis}_genablepat{enable_pattern}_gaxiswait{axis_wait_pattern}_aximmpoll{aximm_poll_rate}_wbfact{g_wb_factor}",
      generics=dict(g_enable_pattern=enable_pattern,g_axis_wait_pattern=axis_wait_pattern,g_aximm_poll_rate=aximm_poll_rate,g_wb_factor=g_wb_factor,g_in_dat_w=data_bit_width))
    offset_db=-16.5
    for func_to_test in func_to_testV:
      testbench.add_config(
        pre_config=make_nci_preconfig(fftsize,data_bit_width,func_to_test,frames_per_output,offset_db,use_aximm,use_axis),
        post_check=make_nci_postcheck(fftsize,data_bit_width,func_to_test,frames_per_output,offset_db,use_aximm,use_axis),
        name=f"nci_functest{func_to_test}_fftsize{fftsize}_dw{data_bit_width}_frames{frames_per_output}_offset{offset_db}_useaximm{use_aximm}_use_axis{use_axis}_genablepat{enable_pattern}_gaxiswait{axis_wait_pattern}_aximmpoll{aximm_poll_rate}_wbfact{g_wb_factor}",
        generics=dict(g_enable_pattern=enable_pattern,g_axis_wait_pattern=axis_wait_pattern,g_aximm_poll_rate=aximm_poll_rate,g_wb_factor=g_wb_factor,g_in_dat_w=data_bit_width))
    func_to_test=1
    g_wb_factor=16
    testbench.add_config(
      pre_config=make_nci_preconfig(fftsize,data_bit_width,func_to_test,frames_per_output,offset_db,use_aximm,use_axis),
      post_check=make_nci_postcheck(fftsize,data_bit_width,func_to_test,frames_per_output,offset_db,use_aximm,use_axis),
      name=f"nci_functest{func_to_test}_fftsize{fftsize}_dw{data_bit_width}_frames{frames_per_output}_offset{offset_db}_useaximm{use_aximm}_use_axis{use_axis}_genablepat{enable_pattern}_gaxiswait{axis_wait_pattern}_aximmpoll{aximm_poll_rate}_wbfact{g_wb_factor}",
      generics=dict(g_enable_pattern=enable_pattern,g_axis_wait_pattern=axis_wait_pattern,g_aximm_poll_rate=aximm_poll_rate,g_wb_factor=g_wb_factor,g_in_dat_w=data_bit_width))
    frames_per_output=64
    for g_wb_factor in wb_factorV:
      testbench.add_config(
        pre_config=make_nci_preconfig(fftsize,data_bit_width,func_to_test,frames_per_output,offset_db,use_aximm,use_axis),
        post_check=make_nci_postcheck(fftsize,data_bit_width,func_to_test,frames_per_output,offset_db,use_aximm,use_axis),
        name=f"nci_Lfunctest{func_to_test}_fftsize{fftsize}_dw{data_bit_width}_frames{frames_per_output}_offset{offset_db}_useaximm{use_aximm}_use_axis{use_axis}_genablepat{enable_pattern}_gaxiswait{axis_wait_pattern}_aximmpoll{aximm_poll_rate}_wbfact{g_wb_factor}",
        generics=dict(g_enable_pattern=enable_pattern,g_axis_wait_pattern=axis_wait_pattern,g_aximm_poll_rate=aximm_poll_rate,g_wb_factor=g_wb_factor,g_in_dat_w=data_bit_width))
    axis_wait_pattern=3
    testbench.add_config(
      pre_config=make_nci_preconfig(fftsize,data_bit_width,func_to_test,frames_per_output,offset_db,use_aximm,use_axis),
      post_check=make_nci_postcheck(fftsize,data_bit_width,func_to_test,frames_per_output,offset_db,use_aximm,use_axis),
      name=f"nci_Lfunctest{func_to_test}_fftsize{fftsize}_dw{data_bit_width}_frames{frames_per_output}_offset{offset_db}_useaximm{use_aximm}_use_axis{use_axis}_genablepat{enable_pattern}_gaxiswait{axis_wait_pattern}_aximmpoll{aximm_poll_rate}_wbfact{g_wb_factor}",
      generics=dict(g_enable_pattern=enable_pattern,g_axis_wait_pattern=axis_wait_pattern,g_aximm_poll_rate=aximm_poll_rate,g_wb_factor=g_wb_factor,g_in_dat_w=data_bit_width))


  else: #do long test
    func_to_testV=[0,1,2,3]
    offset_dbV=[-16.25,16.25]
    enable_patternV=[0,1,2,3,4]
    poll_rateV = [1, 100]
    wb_factorV = [1,16]

    for g_wb_factor in wb_factorV:
      for func_to_test in func_to_testV:
          for offset_db in offset_dbV:
              for enable_pattern in enable_patternV:
                  for axis_wait_pattern in enable_patternV:
                      for aximm_poll_rate in poll_rateV:
                          testbench.add_config(
                              pre_config=make_nci_preconfig(fftsize,data_bit_width,func_to_test,frames_per_output,offset_db,use_aximm,use_axis),
                              post_check=make_nci_postcheck(fftsize,data_bit_width,func_to_test,frames_per_output,offset_db,use_aximm,use_axis),
                              name=f"nci_longfunctest{func_to_test}_fftsize{fftsize}_dw{data_bit_width}_frames{frames_per_output}_offset{offset_db}_useaximm{use_aximm}_use_axis{use_axis}_genablepat{enable_pattern}_gaxiswait{axis_wait_pattern}_aximmpoll{aximm_poll_rate}_wbfact{g_wb_factor}",
                              generics=dict(g_enable_pattern=enable_pattern,g_axis_wait_pattern=axis_wait_pattern,g_aximm_poll_rate=aximm_poll_rate,g_wb_factor=g_wb_factor,g_in_dat_w=data_bit_width))

  #testbench.add_config(name="InputIntFracLargerSatRound",generics=dict(g_input_int_width=7,g_input_frac_width=8,g_output_int_width=5,g_output_frac_width=4,g_do_saturate=True,g_do_rounding=True))




