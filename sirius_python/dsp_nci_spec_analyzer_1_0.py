#--------------------------------------------------------------------------------
#--
#-- Unit name:  dsp_nci_spec_analyzer_1_0
#-- Created by: Matthew Schiller
#-- Description: Fixed point model for NCO spec analyzer
#
#--------------------------------------------------------------------------------
#--Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
#-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
#--------------------------------------------------------------------------------
import numpy as np
#import matplotlib.pyplot as plt
#import sys
#import os
import sirius_python.math_round_sat_1_0 as math_rs
import sirius_python.math_log10_1_0 as math_log10
#from math_round_sat_1_0 import roundsat;
from scipy.fft import fftshift
from scipy.fft import fft

#from sirius_python.math_log10_1_0 import math_log10_fp as math_log10;
#from sirius_python.math_round_sat_1_0 import roundsat as roundsat;
def dsp_nci_spec_analyzer_1_0_fp (datain,func_to_test,frames_per_output,fftsize,c_output_fractional_bits,c_output_integer_bits,offset_db):
  if np.mod(datain.shape[0],fftsize)>0:
    print("Truncating input data to a multiple of FFTsize")
    datain = datain[1:(fftsize)*(datain.shape[0]//fftsize)]
  data = np.transpose(np.reshape(datain,((np.shape(datain)[0]//(fftsize)),(fftsize))))
  if np.mod(data.shape[1],frames_per_output)>0:
    data = data[0:data.shape[1]-np.mod(data.shape[1],frames_per_output),:]
  datas1 = np.reshape(data,[fftsize,-1,frames_per_output])

  mag = np.real(np.multiply(datas1,np.conjugate(datas1)))
  if func_to_test==0:
    nci_result = np.squeeze(mag[:,:,frames_per_output-1])
  elif func_to_test==1:
    nci_result = np.squeeze(np.sum(mag,2))
  elif func_to_test==2:
    nci_result = np.squeeze(np.max(mag,2))
  else: #3
    nci_result = np.squeeze(np.min(mag,2))
  logdb = math_log10.math_log10_fp(np.transpose(nci_result),10,c_output_fractional_bits,c_output_integer_bits)
  logdb = logdb + offset_db
  return logdb

def main():
  c_input_data_width = 16
  func_to_test = 1
  frames_per_output = 32
  fft_size=8192
  d_indices = np.arange(0,2*frames_per_output*(fft_size))
  # Generate a full scale cw with 12-bits
  data = 500*np.exp(1.0j * 2*np.pi * d_indices*(-2e9/7e9))
  noise = np.random.normal(0, 256, size=(data.shape[0]))
  data = data + noise
  data = np.reshape(data,(-1,fft_size))
  data = fftshift(fft(data))
  data = np.reshape(data,-1)
  data = math_rs.roundsat(data/256,1,c_input_data_width,0,1,1,1)
  nci_data = dsp_nci_spec_analyzer_1_0_fp(data,func_to_test,frames_per_output,fft_size,8,24,0)


if __name__=="__main__":
    main()

