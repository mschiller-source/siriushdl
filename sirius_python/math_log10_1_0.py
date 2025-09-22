#--------------------------------------------------------------------------------
#--
#-- Unit name:  math_log10_1_0.py
#-- Created by: Matthew Schiller
#-- Description: Fixed point model for log10 block
#
#--------------------------------------------------------------------------------
#--Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
#-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
#--------------------------------------------------------------------------------
import numpy as np
#import matplotlib.pyplot as plt
import sys
import os 

#dir_path = os.path.dirname(os.path.realpath(__file__))
#print(dir_path)
#path_to_siriushdl_ip = os.path.join(dir_path,"../")
#sys.path.append(path_to_siriushdl_ip)
import sirius_python.math_round_sat_1_0 as mrnd

def math_log10_fp(mag,g_output_multiply,g_output_fractional_bits,output_integer_bits):
  #mag = np.multiply(data,np.conj(data))
  mask = mag<1
  mag[mask] = 0.1
  log_data = np.log10(mag)
  log_data[log_data<0] = 0
  log_data = np.multiply(g_output_multiply,log_data)
  #log_data = np.multiply(log_data,pow(2,(g_output_fractional_bits)))
  log_data = mrnd.roundsat(log_data,0,output_integer_bits,g_output_fractional_bits,1,1,0)
  return log_data

def main():
    g_output_multiply = 10
    g_output_fractional_bits = 8
    g_output_data_bits = 32
    data= np.asarray([0,1,10,100,1000,10000,100000,10,100,1000,10000]) + 1j * np.asarray([0,0,0,0,0,0,0,-10,-100,1000,-2000]); 
    testdata = math_log10_fp(np.real(np.multiply(data,np.conj(data))),g_output_multiply,g_output_fractional_bits,g_output_data_bits-g_output_fractional_bits)
    
if __name__=="__main__":
    main()