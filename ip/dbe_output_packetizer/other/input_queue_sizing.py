###############################################################################
# NRAO ngVLA
# SiriusHDL Library
###############################################################################
# Calculator to size the sample buffer
###############################################################################
# Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
# Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
###############################################################################
clockRateMhz = 415.71825
clockPeriodNs = float(1/clockRateMhz*1E3)

l1RateGbps = 400
packetSize = 2967

l2RateGbps = float(l1RateGbps * packetSize / (packetSize+20))
requiredStoragePerSubband = packetSize - 92
wordSizeBytes = 16

readTimePerPacketNs =  float(packetSize * 8 / l2RateGbps)
readTimePerPacketClocks = readTimePerPacketNs / clockPeriodNs

numSubbands = 35