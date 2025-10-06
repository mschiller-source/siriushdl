##################################################################################
# Various classes and functions for managing Ethernet in cocotb
##################################################################################
# Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
# Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
##################################################################################
# Container class for the IEEE 802.1Q VLAN structure
class Vlan:
  def __init__(self):
    self.tpid = 0
    self.pbit = 0
    self.dei  = 0
    self.vid  = 0

  def asInt(self):
    vlanInt = 0
    vlanInt += (self.tpid<<16) # vlan[31:16]
    vlanInt += (self.pbit<<13) # vlan[15:13]
    vlanInt += (self.dei<<12)  # vlan[12]
    vlanInt += (self.vid<<0)   # vlan[11:0]
    return vlanInt

  def __str__(self):
    return f"{self.asInt()}"

  def __int__(self):
    return self.asInt()

# Container class for IPv4 Address
class Ipv4Addr:
  def __init__(self,ipAddrStr:str):
    self.ipAddrStr = ipAddrStr

  def asOctets(self)->list[int]:
    return [int(octetStr) for octetStr in self.ipAddr.split(".")]

  def asInt(self):
    ipAddrOctets = self.asOctets()
    ipAddrInt = 0
    ipAddrInt += (ipAddrOctets[0]<<24) # ipv4Addr[31:24]
    ipAddrInt += (ipAddrOctets[1]<<16) # ipv4Addr[23:16]
    ipAddrInt += (ipAddrOctets[2]<<8)  # ipv4Addr[15:8]
    ipAddrInt += (ipAddrOctets[3]<<0)  # ipv4Addr[7:0]
    return ipAddrInt

  def __str__(self):
    return self.ipAddrStr

  def __int__(self):
    return self.asInt()

# Container class for the DBE Output Packetizer Egress Port Config
class EgressPortConfig:
  def __init__(self):
    self.portId   = 0
    self.macDa    = 0
    self.macSa    = 0
    self.numVlans = 0
    self.vlan1    = Vlan()
    self.vlan2    = Vlan()
    self.etype    = 0
    self.dscp     = 0
    self.ipv4Sa   = Ipv4Addr("0.0.0.0")
    self.udpDp    = 0
    self.udpSp    = 0

# Container class for the DBE Output Packetizer Stream Config
class StreamConfig:
  def __init__(self):
    self.streamValid = 0
    self.streamId    = 0
    self.ipv4Da      = Ipv4Addr("0.0.0.0")
    self.udpDp       = 0
    self.udpSp       = 0
    self.pktSize     = 0
    self.txRate      = 0
    self.egrPortId   = 0
    self.broadcast   = 0
    self.snoop       = 0

class DbeOutputPacketizerConfig:
  def __init__(self, numEgressPorts, numStreams):
    self.numEgressPorts = numEgressPorts
    self.egressPortConfigs = [EgressPortConfig()] * self.numEgressPorts
    self.numStreams = numStreams
    self.streamConfigs = [StreamConfig()] * self.numStreams
