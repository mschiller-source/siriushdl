#--------------------------------------------------------------------------------
#--
#-- Unit name:  cocotb_dbe_subband_generator_overlap_buffer_1_0
#-- Created by: Matthew Schiller
#-- Created on: Jan 2, 2025
#-- Description: CoCoTB Testbench for sbg_overlap_buffer
#
#--------------------------------------------------------------------------------
#--Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
#-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
#--------------------------------------------------------------------------------
import dbe_proto_top_consts as dbe_mm
import sirius_hdl_coco_helpers_1_0 as coco_helpers

async def start_scheduler(axil_master,dut,baseaddr,bankid,timestamp):
    #timestamp is the full samplerate and should be a multipleof 16, however if it's not it's going to get shifted by 16 anyway
    assert bankid<=3,"Bankid too high can't be implemented"
    word_to_write = ((bankid<<dbe_mm.DBE_SUBBAND_GENERATOR_SUBBANDGENSCHEDULETIMESTAMP_BANKID_OFFSET)&dbe_mm.DBE_SUBBAND_GENERATOR_SUBBANDGENSCHEDULETIMESTAMP_BANKID)
    word_to_write = word_to_write + (((timestamp//16)<<dbe_mm.DBE_SUBBAND_GENERATOR_SUBBANDGENSCHEDULETIMESTAMP_TIMESTAMP_OFFSET)&dbe_mm.DBE_SUBBAND_GENERATOR_SUBBANDGENSCHEDULETIMESTAMP_TIMESTAMP)
    await coco_helpers.write_axi_int(axil_master,baseaddr+dbe_mm.ADDR_DBE_SUBBAND_GENERATOR_SUBBANDGENSCHEDULETIMESTAMP,word_to_write,8)

async def ifft_filt_write(axil_master,dut,baseaddr,ifftprocnum,samples_wide,coefI,coefQ):
    addrI = baseaddr + dbe_mm.ADDR_DBE_SUBBAND_GENERATOR_IFFTPROCESSOR0I + ifftprocnum*2*dbe_mm.DBE_SUBBAND_GENERATOR_IFFTPROCESSOR0I_SIZE
    addrQ = baseaddr + dbe_mm.ADDR_DBE_SUBBAND_GENERATOR_IFFTPROCESSOR0Q + ifftprocnum*2*dbe_mm.DBE_SUBBAND_GENERATOR_IFFTPROCESSOR0I_SIZE
    depth_of_ram = (dbe_mm.DBE_SUBBAND_GENERATOR_IFFTPROCESSOR0I_SIZE//4)//samples_wide
    for idx in range(len(coefI)):
        coef_to_writeI = coefI[idx]
        coef_to_writeQ = coefQ[idx]
        ram_to_write = (idx%samples_wide)
        idx_to_write = idx//samples_wide
        addr_to_writeI = addrI + 4*(ram_to_write*depth_of_ram + idx_to_write)
        addr_to_writeQ = addrQ + 4*(ram_to_write*depth_of_ram + idx_to_write)
        await coco_helpers.write_axi_int(axil_master,addr_to_writeI,coef_to_writeI)
        await coco_helpers.write_axi_int(axil_master,addr_to_writeQ,coef_to_writeQ)


async def subband_config_write(axil_master,dut,baseaddr,bankid,ifftprocnum,config:coco_helpers.sg_sched_subband_config):
                               #stream_num:list[int],ifft_scale_sched:list[int],ifft_size:list[int],postifftgain:list[int],ncofreq:list[int],ncophase:list[int],nco_dither:list[int],subband_center:list[int],subband_overlap:list[int],outputgain:list[int],postifftdecimations:list[int]):
    # Calculate the baseaddr for this specific IFFT processnumber/bankid/etc
    
    for idx,stmnum in enumerate(config.stream_num):
        
        baddr = baseaddr + dbe_mm.ADDR_DBE_SUBBAND_GENERATOR_SUBBANDCONFIGRAM + ((bankid&0x3)<<10) + ((ifftprocnum&0x3)<<8) + idx*32
        dut._log.info(f"Writing Subband Config for bank={bankid},ifft={ifftprocnum},subband={idx} at baddr={baddr:#x}\n")
        wordtemp = ((config.stream_num[idx]<<dbe_mm.DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_SUBBANDMODECONFIG_STREAMNUMBER_OFFSET)&dbe_mm.DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_SUBBANDMODECONFIG_STREAMNUMBER)
        wordtemp = wordtemp + ((config.ifft_scale_sched[idx]<<dbe_mm.DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_SUBBANDMODECONFIG_IFFT_SCALE_SCHEDULE_OFFSET)&dbe_mm.DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_SUBBANDMODECONFIG_IFFT_SCALE_SCHEDULE)
        wordtemp = wordtemp + ((config.ifft_size[idx]<<dbe_mm.DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_SUBBANDMODECONFIG_IFFTSIZE_OFFSET)&dbe_mm.DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_SUBBANDMODECONFIG_IFFTSIZE)
        wordtemp = wordtemp + ((config.postifftdecimation[idx]<<dbe_mm.DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_SUBBANDMODECONFIG_POSTIFFTDECIMATIONS_OFFSET)&dbe_mm.DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_SUBBANDMODECONFIG_POSTIFFTDECIMATIONS)
        # Set the Subband Enable for all of these that we have settings for.
        wordtemp = wordtemp + ((1<<dbe_mm.DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_SUBBANDMODECONFIG_SUBBANDENABLE_OFFSET)&dbe_mm.DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_SUBBANDMODECONFIG_SUBBANDENABLE)
        await coco_helpers.write_axi_int(axil_master,baddr+dbe_mm.ADDR_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_SUBBANDMODECONFIG,wordtemp)
        # Form word4, which is just IFFTgain
        wordtemp = config.postifftgain[idx]
        await coco_helpers.write_axi_int(axil_master,baddr+dbe_mm.ADDR_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_POSTIFFTGAIN,wordtemp)
        # Form word8, which is the upper 32 bits of NCOFreq
        wordtemp = (config.ncofreq[idx]>>dbe_mm.DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_NCOCONTROL_NCOFREQLSB_WIDTH)
        await coco_helpers.write_axi_int(axil_master,baddr+dbe_mm.ADDR_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_NCOFREQ,wordtemp)
        # Form wordC, which is the upper 32 bits of NCOPhase
        wordtemp = (config.ncophase[idx]>>dbe_mm.DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_NCOCONTROL_NCOPHASELSB_WIDTH)
        await coco_helpers.write_axi_int(axil_master,baddr+dbe_mm.ADDR_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_NCOPHASE,wordtemp)
        # Form Word 0x10
        wordtemp = ((config.nco_dither[idx]<<dbe_mm.DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_NCOCONTROL_NCODITHER_OFFSET)&dbe_mm.DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_NCOCONTROL_NCODITHER)
        wordtemp = wordtemp + ((config.ncofreq[idx]<<dbe_mm.DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_NCOCONTROL_NCOFREQLSB_OFFSET)&dbe_mm.DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_NCOCONTROL_NCOFREQLSB)
        wordtemp = wordtemp + ((config.ncophase[idx]<<dbe_mm.DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_NCOCONTROL_NCOPHASELSB_OFFSET)&dbe_mm.DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_NCOCONTROL_NCOPHASELSB)
        await coco_helpers.write_axi_int(axil_master,baddr+dbe_mm.ADDR_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_NCOCONTROL_NCODITHER,wordtemp)
        # Form word 0x14
        wordtemp = ((config.subband_center[idx]<<dbe_mm.DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_SUBBANDOFFSETS_SUBBANDCENTERIDX_OFFSET)&dbe_mm.DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_SUBBANDOFFSETS_SUBBANDCENTERIDX)
        wordtemp = wordtemp + ((config.subband_overlap[idx]<<dbe_mm.DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_SUBBANDOFFSETS_SUBBANDOVERLAP_OFFSET)&dbe_mm.DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_SUBBANDOFFSETS_SUBBANDOVERLAP)
        await coco_helpers.write_axi_int(axil_master,baddr+dbe_mm.ADDR_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_SUBBANDOFFSETS,wordtemp)
        # Form word 0x18
        wordtemp = config.outputgain[idx]
        await coco_helpers.write_axi_int(axil_master,baddr+dbe_mm.ADDR_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_OUTPUTGAIN,wordtemp)
        # Form word 0x1C, which is the EthQuantise word
        wordtemp = ((config.ethquantize[idx]<<dbe_mm.DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_ETHSETTINGS_ETHQUANTIZE_OFFSET)&dbe_mm.DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_ETHSETTINGS_ETHQUANTIZE)
        await coco_helpers.write_axi_int(axil_master,baddr+dbe_mm.ADDR_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_ETHSETTINGS,wordtemp)
    if len(config.stream_num)<8:
        dut._log.info(f"Writing Disabled Subband Config for bank={bankid},ifft={ifftprocnum},subband={len(config.stream_num)}\n")
        baddr = baseaddr + dbe_mm.ADDR_DBE_SUBBAND_GENERATOR_SUBBANDCONFIGRAM + ((bankid&0x3)<<10) + ((ifftprocnum&0x3)<<8) + len(config.stream_num)*32
        # we need to write a disabled subband
        wordtemp = 0
        await coco_helpers.write_axi_int(axil_master,baddr+dbe_mm.ADDR_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_SUBBANDMODECONFIG,wordtemp)
        await coco_helpers.write_axi_int(axil_master,baddr+dbe_mm.ADDR_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_POSTIFFTGAIN,wordtemp)
        await coco_helpers.write_axi_int(axil_master,baddr+dbe_mm.ADDR_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_NCOFREQ,wordtemp)
        await coco_helpers.write_axi_int(axil_master,baddr+dbe_mm.ADDR_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_NCOPHASE,wordtemp)
        await coco_helpers.write_axi_int(axil_master,baddr+dbe_mm.ADDR_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_NCOCONTROL_NCODITHER,wordtemp)
        await coco_helpers.write_axi_int(axil_master,baddr+dbe_mm.ADDR_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_SUBBANDOFFSETS,wordtemp)
        await coco_helpers.write_axi_int(axil_master,baddr+dbe_mm.ADDR_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_OUTPUTGAIN,wordtemp)
        await coco_helpers.write_axi_int(axil_master,baddr+dbe_mm.ADDR_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_ETHSETTINGS,wordtemp)

def gen_header_word(sample_count:int,
                    samples_per_packet:int,
                    link_valid:int,
                    cc_flag:int,
                    fft_scale_schedule:int,
                    fpga_chn:list[int]=[0,1],
                    txcvrid:list[int]=[2,4],
                    stream_number:int=0xdeadbeef,
                    epoch:int=0x12345678,
                    ifft_scale_sched:int=0,   # All IFFT settings are zeroed out for use in the overlapbuffer where these fields are zero.
                    ifft_size:int=0,
                    postifft_gain:int=0,
                    nco_freq:int=0,
                    nco_phase:int=0,
                    nco_dither:int=0,
                    subband_center:int=0,
                    subband_overlap:int=0,
                    final_gain:int=0,
                    postifftdec:int=0,
                    ethquantise:int=0
                    ):
    #header word!  Generate a header
    header_word = stream_number&0xFFFFFFFF # set the 32-bit stream number 
    header_word = header_word + ((epoch&0xFFFFFFFF)<<32) # set the EPOCH to something fun as well
    header_word = header_word + ((sample_count&0xFFFFFFFFFFFFFFFF)<<64)
    header_word = header_word + ((fpga_chn[0]&0xFF)<<128)
    header_word = header_word + ((txcvrid[0]&0xFF)<<136)
    header_word = header_word + ((fpga_chn[1]&0xFF)<<144)
    header_word = header_word + ((txcvrid[1]&0xFF)<<152)
    header_word = header_word + ((samples_per_packet&0x3FFFFFFF)<<160)
    header_word = header_word + ((link_valid&0x1)<<190)
    header_word = header_word + ((cc_flag&0x1)<<191)
    #print(f"Header word before A: {header_word} = {header_word:#x}")
    header_word = header_word + ((fft_scale_schedule&0xFFFF)<<192)
    header_word = header_word + ((ethquantise&0xFF)<<208)
    #print(f"Header word before B: {header_word} = {header_word:#x}")
    header_word = header_word + ((ifft_scale_sched&0xFFF)<<216)
    #print(f"Header word before C: {header_word} = {header_word:#x}")
    header_word = header_word + ((ifft_size&0xF)<<228)
    #print(f"Header word before D: {header_word} = {header_word:#x}")
    header_word = header_word + ((postifft_gain&0x3FFFF)<<232)
    #print(f"Header word before E: {header_word} = {header_word:#x}")
    header_word = header_word + ((nco_freq&0xFFFFFFFFF)<<250)
    #print(f"Header word before F: {header_word} = {header_word:#x}")
    header_word = header_word + ((nco_phase&0xFFFFFFFFF)<<286)
    #print(f"Header word before G: {header_word} = {header_word:#x}")
    header_word = header_word + ((nco_dither&0xFF)<<322)
    #print(f"Header word before H: {header_word} = {header_word:#x}")
    header_word = header_word + ((subband_center&0xFFFF)<<330)
    #print(f"Header word before I: {header_word} = {header_word:#x}")
    header_word = header_word + ((subband_overlap&0xFFFF)<<346)
    #print(f"Header word before J: {header_word} = {header_word:#x}")
    header_word = header_word + ((final_gain&0x3FFFF)<<362)
    #print(f"Header word before K: {header_word} = {header_word:#x}")
    header_word = header_word + ((postifftdec&0x3)<<380)
    #print(f"Header word before L: {header_word} = {header_word:#x}")
    return header_word