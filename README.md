# SiriusHDL
SiriusHDL is a shared opensource VHDL library for sharing code between Radio Telescope design teams and other interested parties.  The library is intended to contain basic building
blocks required to build high speed Signal Processing designs in Xilinx and Intel FPGA products.  It was originally developed as the base block set for the ngVLA Digital Back End 
Processor as documented at [ngVLA Project](https://ngvla.nrao.edu)

## File Structure

Files will be organized into the following directory structure
1. Docs
   - SiriusHDL_HDL_Style_Guide.adoc
   - SiriusHDL_Getting_Started_Guide.adoc
2. ip
   - module_name
     - metadata.toml
     - docs
       - module_name_V1_0.adoc
     - hdl
       - module_name_V1_0.vhd 
       - submodule_name_V1_0.vhd
     - testbench
       - tb_module_name_V1_0.vhd
       - tb_submodule_name_V1_0.vhd
       - test_stim.bin
     - other
       - gen_test_stim.m
2. external_ip
     - GIT submodules of dependent libraries. 
3. scripts (scripts for simulating the whole library or other tasks not specific to an ip)
4. run.py (Vunit configuration file)
5. README.md
5. LICENSE
## Planned Modules
1. pkg_sirius_def.vhd  
   - Contains type definitions used Library-wide
   - (note this file will not be versioned in the filename)
2. pkg_sirius_func.vhd
   - Contains Functions used library-wide
3. cc_toggle_sync_1_0
   - Clock Crossing Toggle Sync Register
4. cc_ack_sync_1_0
   - Clock Crossing Ack-Based Synchronizer
5. cc_bus_ack_sync_1_0
   - Clock Crossing Ack-based Synchronizer for bus-data with a valid signal
6. dual_port_memory
   - Dual port, dual clock Memory
7. fifo_sync_1_0
   - Synchronous (one clock) FIFO
8. fifo_async_1_0
   - Asynchronous (dual clock) FIFO
9. math_complex_mult_1_0
   - Complex Multiplier
   - Will support seperate I/Q inputs or time-multiplexed I/Q inputs
10. math_round_sat_1_0
   - Implements Round Nearest Even rounding + Saturation
   - Provides error output when saturating
11. axi_lite_interconnect_1_0
   - Provides AXI Memory Map Interconnect and address decoding
12. parallel_fir_1_0
   - FIR Filter designed to operates on data sampled at an Integer multiple of the clock rate
   - Features AXI bus reprogrammable Coefficients
   - Generic controlled Data width, and number of DSP elements
   - Can Accept either real or complex data.  Complex data is time-multiplexed and will be treated as two real-streams.
13. parellel_fft_1_0
   - Implements a Radix2 FFT using parallel processing
   - Accepts FFTSize inputs (with time-multiplexed I/Q data) and provides FFTsize outputs (with time-multiplexed I/Q data)
   - Note: Not suitable for large FFTsizes
14. parallel_lookup_nco_1_0

   




       
    


