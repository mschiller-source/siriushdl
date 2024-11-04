import matplotlib.pyplot as plt
from matplotlib.ticker import MultipleLocator
import numpy as np
import math,copy

###########################################
# Configuration parameters
###########################################
# numVlanTags: Number of VLAN tags the generated Ethernet packets will contain in their 802.1q tag stack
numVlanTags = 0

# numReqSubBands: Target number of sub-bands each 400G Ethernet port must support to meet DBE0303
numReqSubBands= 35

# analyzeUpToRequirement: The goal is to maximize the number of sub-bands delivered across a 400G port.
#                         However, DBE0304 suggests that the number of sub-bands required may be fewer than what can actually be delivered for some sub-bands.
#                         By setting this parameter to False, the maximum number of sub-bands achievable are analyzed
#                         By setting this parameter to True, the maximum number of sub-bands achievable up to the requirement (numReqSubBands) are analyzed
analyzeUpToRequirement= False

# quantizationDict: Dictionary with the quantization level as the key.
#                   Each entry will eventually contain a tuple containing:
#                       (the min pkt size to achieve the max number of sub-bands, the max number of achievable sub-bands)
quantizationDict= dict.fromkeys([4, 8, 10, 11, 12, 16])

# packetGeneratorClkMhz: Clock speed the packet generator will run at in MHz
packetGeneratorClkMhz= 390.625

# packetGeneratorSegments: Number of discrete segments the packet generators output bus will contain
packetGeneratorSegments = 8

# numDspSubSystemsPerPacketGenerator: Defines how many DSP sub-systems are connected to one packet generator (1--> ~200G output; 2 --> ~400G output)
numDspSubSystemsPerPacketGenerator = 2

# msps: Msamples per second; number of Msamples (1 sample = {I,Q}) for a given polarization that a DSP sub-system will produce
msps = 250

# maxSubBandsPerDspSubSystem: Maximum number of sub-bands the DSP sub-system can produce
maxSubBandsPerDspSubSystem = 28

###########################################
# Common constants used throughout
###########################################
# Ethernet
maxMtu = 9600
vrtPktOverhead = 92
vlanTagOverhead = 4
ethFramingOverhead = 20
minVrtPacketSize = vrtPktOverhead + vlanTagOverhead*numVlanTags

# Establish some basic assumptions about the architecture of the packet generator
packetGeneratorOutputBusBits = 512 * numDspSubSystemsPerPacketGenerator
packetGeneratorEthernetLinkSpeedTarget = 200 * numDspSubSystemsPerPacketGenerator

# DSP sub-system architecture assumptions
totalSubBandSamples = 224
subBandOutputIntervalUs = float(totalSubBandSamples / msps)

# numSubBandChunkWords: Number of data words (exclusive of header) that are transferred to the packet generator by the DSP sub-system
numSubBandChunkWords = 14

# numSamplesPerWord: Number of samples (1 sample = {I,Q}) contained in 1 word transferred by the DSP sub-system
numSamplesPerWord = 16

# maxNumBitsPerIQ: Maximum number of bits the packet generator keeps regardless of how many the DSP sub-system transferred
maxNumBitsPerIQ = 16

# Derived constants that are useful throughout
maxNumBitsPerSample = maxNumBitsPerIQ * 2
maxSubBandChunkWordSizeBits = numSamplesPerWord * maxNumBitsPerSample
segSizeBytes = packetGeneratorOutputBusBits/packetGeneratorSegments / 8
maxSubBandChunkBytes = numSubBandChunkWords * maxSubBandChunkWordSizeBits / 8

#########################################################################################
#########################################################################################
# VRT Payload BW Calculations
#########################################################################################
#########################################################################################
def getEthernetL2BwGbps(ethLinkSpeedGbps, pktSizesNpArray):
    ethL2BwGbps = (ethLinkSpeedGbps* (pktSizesNpArray) / (pktSizesNpArray+ ethFramingOverhead))
    return ethL2BwGbps

def getVRTAvailBwGbps(ethLinkSpeedGbps, numVlanTags, pktSizesNpArray):
    vrtAvailBw = (ethLinkSpeedGbps* (pktSizesNpArray-vrtPktOverhead-vlanTagOverhead*numVlanTags) / (pktSizesNpArray+ ethFramingOverhead))
    return vrtAvailBw

def plotVrtAvailBwGbps(pktSizes, vrtAvailBwGbps):
    fig,axes = plt.subplots()
    plotHandles = []
    plotHandle,= axes.plot(pktSizes,vrtAvailBwGbps, label="numVlanTags={}".format(numVlanTags))
    plotHandles.append(plotHandle)
    
    axes.legend(handles=plotHandles, loc="lower right")
    
    # Setup axis grids
    axes.xaxis.set_major_locator(MultipleLocator(500))
    axes.yaxis.set_major_locator(MultipleLocator(50))
    
    # Label the axes
    axes.set(xlabel="Packet Size (B)", \
           ylabel="Throughput (Gbps)", \
           title="Max VRT 49.2 Signal Data Payload Throughput over {}G Ethernet Link".format(ethLinkSpeed))
    axes.grid(visible=True,which="both",axis="both")

    return plotHandles

#########################################################################################
#########################################################################################
# Number of Supported Sub-band Calculations
#########################################################################################
#########################################################################################
def getNumSupportedSubBands(bitsPerSample, vrtAvailBwGbpsNpArray):
    numVoltages = 2
    numPolarizations = 2
    numSupportedSubBands = (vrtAvailBwGbpsNpArray *1E9) / bitsPerSample / numVoltages / numPolarizations / (msps * 1E6)
    return numSupportedSubBands

def plotNumSupportedSubBands(axes, plotHandles, pktSizes, subBandData, quantization):
    plotHandle, = axes.plot(pktSizes,subBandData, label="{}=bit quantization".format(quantization))
    plotHandles.append(plotHandle)
    return plotHandles

def plotOptimalPacketSize(axes, plotHandles, minPktSize, maxSupportedSubBands):
    plotHandle, = axes.plot(minPktSize,maxSupportedSubBands, "o",\
                          label="{}-byte frame for {} supported sub-bands".format(minPktSize, maxSupportedSubBands))
    plotHandles.append(plotHandle)
    return plotHandles

def plotRequiredSubBands(axes, plotHandles, pktSizes):
    subBands = np.zeros_like(pktSizes)
    subBands.fill(numReqSubBands)
    plotHandle, = axes.plot(pktSizes,subBands, "m--", label="Required number of Sub-bands")
    plotHandles.append(plotHandle)
    return plotHandles

def plotAllSubBandsData(pktSizes, subBandData, quantizationDict):
    fig,axes = plt.subplots()
    plotHandles = []
    subBandDataIndex=0
    for quantization in quantizationDict:
        plotHandles = plotNumSupportedSubBands(axes, plotHandles, pktSizes, subBandData[subBandDataIndex], quantization)
        (optimalPacketSize,maxSupportedSubBands) = quantizationDict[quantization]
        plotHandles = plotOptimalPacketSize(axes, plotHandles, optimalPacketSize, maxSupportedSubBands)
        subBandDataIndex+=1
    plotHandles = plotRequiredSubBands(axes, plotHandles, pktSizes)

    axes.legend(handles=plotHandles, loc="lower right")
    
    # Setup axis grids
    axes.xaxis.set_major_locator(MultipleLocator(500))
    axes.yaxis.set_major_locator(MultipleLocator(5))
    
    # Label the axes
    axes.set(xlabel="Ethernet Frame Size (Bytes)\n(not VRT 49.2 Signal Data payload length)", \
           ylabel="Sub-bands", \
           title="Max Supported Sub-bands over {}G Ethernet Link\n(I+Q; 2 polarizations; {} VLAN Tags; {} MSPS per Sub-band)".format(ethLinkSpeed,numVlanTags,msps))
    axes.grid(visible=True,which="both",axis="both")


#########################################################################################
# Packet Generator Calculations
#########################################################################################
def limitSubBandAnalysis(quantizationTuple, onlyUpToRequirement=True):
    (optimalPacketSize,numSubBands) = quantizationTuple
    if(onlyUpToRequirement==False):
        # Already got the info we need
        pass
    else:
        # If the number of supported sub-bands is less than required, only show the number supported
        if(numSubBands<numReqSubBands):
            # Just use what was already recorded
            pass
        else:
            # If more sub-bands are supported, only analyze the number of sub-bands required
            (optimalPacketSize,numSubBands) = (None, numReqSubBands)

    return (optimalPacketSize,numSubBands)

def getPacketGeneratorThroughputGbps(numBitsPerIandQ, numSubBands, pktSizeNpArray):
    subBandThroughputOnePolarizationGbps = np.empty(pktSizeNpArray.shape,dtype=float)
    for i in range(pktSizeNpArray.shape[0]):
        vrtSignalDataPayloadLength = pktSizeNpArray[i]-vrtPktOverhead-vlanTagOverhead*numVlanTags
        numSamplesToFillPayload = vrtSignalDataPayloadLength * 8 / (numBitsPerIandQ*2)
        numWordsToFillPayload = numSamplesToFillPayload /numSamplesPerWord 
        numChunksToFillPayload = numWordsToFillPayload / numSubBandChunkWords
        txIntervalUs = (numChunksToFillPayload * subBandOutputIntervalUs) 
        subBandThroughputOnePolarizationGbps[i] = numSubBands * float(pktSizeNpArray[i] * 8 / txIntervalUs / 1E3)
    return subBandThroughputOnePolarizationGbps*numDspSubSystemsPerPacketGenerator

def getSegmentedBusThroughputGbps(busWidthBits, busClkMhz, segSizeBytes, ethFrameSizeBytesNpArray):
    if(busWidthBits % (segSizeBytes*8) != 0):
        raise Exception("Segment size ({} bytes) must be a multiple of the bus width ({} bits)".format(segSizeBytes,busWidthBits))

    busSpeedGbps = float(busWidthBits*busClkMhz/1E3)
    efficiency = np.empty(ethFrameSizeBytesNpArray.shape, dtype=float)
    for i in range(ethFrameSizeBytesNpArray.shape[0]):
        packetGeneratorSegmentsUsed = math.ceil(ethFrameSizeBytesNpArray[i] / segSizeBytes)
        efficiency[i] = float(ethFrameSizeBytesNpArray[i] / (packetGeneratorSegmentsUsed*segSizeBytes))

    return busSpeedGbps * efficiency

def plotGeneratorThroughputData(axes, plotHandles, pktSizes, generatorThroughputData, quantizationDict):
    dataIndex = 0
    for quantization in quantizationDict:
        # The 4-bit quantization requires so little throughput that it makes the graph meaningless
        # Set the min y limit to focus the picture
        if(quantization==4):
            pass
        else:
            quantizationTuple = quantizationDict[quantization]
            (optimalPacketSize,numSubBands) = limitSubBandAnalysis(quantizationTuple, onlyUpToRequirement=analyzeUpToRequirement)
            plotHandle, = axes.plot(pktSizes,generatorThroughputData[dataIndex], label="{}-bit quantization w/ {} sub-bands".format(quantization, numSubBands))
            plotHandles.append(plotHandle)

        dataIndex += 1

    return plotHandles

def plotSegmentedBusThroughput(axes, plotHandles, pktSizes, segmentedBusThroughputGbps):
    plotHandle, = axes.plot(pktSizes,segmentedBusThroughputGbps, label="{}-bit bus w/ {} segments @ {} MHz".format(packetGeneratorOutputBusBits, packetGeneratorSegments, packetGeneratorClkMhz))
    plotHandles.append(plotHandle)
    return plotHandles

def plotEthL2Throughput(axes, plotHandles, pktSizes, ethL2Gbps):
    plotHandle, = axes.plot(pktSizes,ethL2Gbps, label="L2 Capacity over a {}G Ethernet Link".format(packetGeneratorEthernetLinkSpeedTarget))
    plotHandles.append(plotHandle)
    return plotHandles

def plotPacketGeneratorData(pktSizes, generatorThroughputData, segmentedBusThroughputGbps, ethL2Gbps, quantizationDict):
    fig,axes = plt.subplots()
    plotHandles = []

    # Plot the generator throughput based on number of supported sub-bands and quantization level
    plotHandles = plotGeneratorThroughputData(axes, plotHandles, pktSizes, generatorThroughputData, quantizationDict)

    # Plot the capacity of the segmented bus
    plotHandles = plotSegmentedBusThroughput(axes, plotHandles, pktSizes, segmentedBusThroughputGbps)

    # Overlay the L2 capacity of an Ethernet Link
    plotHandles = plotEthL2Throughput(axes, plotHandles,pktSizes, ethL2Gbps)

    axes.legend(handles=plotHandles, loc="lower right")
    
    # Setup axis grids
    axes.xaxis.set_major_locator(MultipleLocator(1000))
    axes.yaxis.set_major_locator(MultipleLocator(5))
    
    # Label the axes
    axes.set(xlabel="Ethernet Frame Size (bytes)\n(not VRT 49.2 Signal Data Payload Length)", \
           ylabel="Throughput (Gbps)", \
           title="Packet Generator Ethernet Frame Throughput (VRT 49.2 Signal Data Packets)\n(I+Q; {} polarization)".format(numDspSubSystemsPerPacketGenerator))
    axes.grid(visible=True,which="both",axis="both")

###########################################
# Available Bandwidth for VRT application
###########################################
pktSizes = np.arange(minVrtPacketSize, maxMtu, 1, dtype=int)
ethLinkSpeed = 400
vrtAvailBwGbps = getVRTAvailBwGbps(ethLinkSpeed, numVlanTags, pktSizes)

# Don't need to plot this but still use the calculations to compute the number of achievable sub-bands
## Start a new figure
#plotVrtAvailBwGbps(axes, plotHandles, pktSizes, vrtAvailBwGbps)

###########################################
# Number of sub-bands
###########################################

pktSizes = np.arange(minVrtPacketSize, maxMtu, 1, dtype=int)
subBandDataIndex = 0
subBandData = []
optimalPacketSizes = []
maxSupportedSubBands = []
for quantization in quantizationDict:
    subBandData.append(getNumSupportedSubBands(quantization,vrtAvailBwGbps))

    # Find the minimum packet size that produces the maximum number of achievable sub-bands
    maxSupportedSubBands= 0
    optimalPktSize = 0
    for pktSizeIndex in range(pktSizes.shape[0]):
        subBandsFloor = math.floor(subBandData[subBandDataIndex][pktSizeIndex])
        # Limit the number of supported sub-bands based on the number that actually exist
        # E.g. it's not possible to have 98 sub-bands using 4-bit quantization over a 400G port since only 56 will be generated
        if(subBandsFloor>=(2*maxSubBandsPerDspSubSystem)):
            maxSupportedSubBands = 2*maxSubBandsPerDspSubSystem
            optimalPktSize = pktSizes[pktSizeIndex]
            break

        elif(subBandsFloor>maxSupportedSubBands):
            maxSupportedSubBands = subBandsFloor
            optimalPktSize = pktSizes[pktSizeIndex]

    # Finally assign the max support sub-bands using the min. pkt size for later use
    quantizationDict[quantization] = (optimalPktSize, maxSupportedSubBands)
    subBandDataIndex += 1

# Start a new figure
plotAllSubBandsData(pktSizes, subBandData, quantizationDict)

###########################################
# Packet Generator Throughput
###########################################

# Plot the required capacity for the number of requested sub-bands
# Start the plot assuming the minimum VRT signal data payload waits for 1 chunk to complete
pktSizes = np.arange(vrtPktOverhead+vlanTagOverhead*numVlanTags+maxSubBandChunkBytes, maxMtu, 1, dtype=int)
generatorThroughputData = []
for quantization in quantizationDict:
    quantizationTuple = quantizationDict[quantization]
    (optimalPacketSize,numSubBands) = limitSubBandAnalysis(quantizationTuple, onlyUpToRequirement=analyzeUpToRequirement)
    
    generatorThroughputData.append(getPacketGeneratorThroughputGbps(quantization, numSubBands, pktSizes))

segmentedBusThroughputGbps = getSegmentedBusThroughputGbps(packetGeneratorOutputBusBits, packetGeneratorClkMhz, segSizeBytes, pktSizes)
ethL2Gbps = getEthernetL2BwGbps(packetGeneratorEthernetLinkSpeedTarget, pktSizes)

# Start a new figure
plotPacketGeneratorData(pktSizes,generatorThroughputData,segmentedBusThroughputGbps,ethL2Gbps,quantizationDict)

###########################################
# Reveal the final plots
###########################################
plt.show()
