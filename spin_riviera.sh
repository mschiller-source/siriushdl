#!/bin/bash
echo LM_LICENSE_FILE=$LM_LICENSE_FILE
licenses_available=0
iteration=0
#sudo apt-get update -y
#sudo apt-get install -y iputils-ping
ifconfig
while [ $licenses_available -eq 0 ]
do
  #ping -c 4 146.88.9.29
  echo "Checking Licenses iteration " $iteration
  /tools/quartus/2025.3/flexlm/lmutil lmstat -c 27009@creon.cv.nrao.edu -f RIVIERA_VHDL_SIMULATION 
  if [ $? -gt 0 ]; then
    echo "Error Checking License status... Spinning after 10 seconds"
    sleep 10
    iteration=$(($iteration+1))
    continue
  fi
  total_licenses=`/tools/quartus/2025.3/flexlm/lmutil lmstat -c 27009@creon.cv.nrao.edu -f RIVIERA_VHDL_SIMULATION  |grep -i "in use"|head -n 1|awk '{print $6}'`
  if [ $? -gt 0 ]; then
    echo "Error Checking License status... Spinning after 10 seconds"
    sleep 10
    iteration=$(($iteration+1))
    continue
  fi
  licenses_used=`/tools/quartus/2025.3/flexlm/lmutil lmstat -c 27009@creon.cv.nrao.edu -f RIVIERA_VHDL_SIMULATION  |grep -i "in use"|head -n 1|awk '{print $11}'`
  if [ $? -gt 0 ]; then
    echo "Error Checking License status... Spinning after 10 seconds"
    sleep 10
    iteration=$(($iteration+1))
    continue
  fi
  if [ -z "$total_licenses" ]; then
    echo "Null Total Licenses Error Checking License status .... spinning after 10 seconds"
    sleep 10
    iteration=$(($iteration+1))
    continue
  fi
  if [ -z "$licenses_used" ]; then
    echo "Null licenses used Error Checking License status .... spinning after 10 seconds"
    sleep 10
    iteration=$(($iteration+1))
    continue
  fi
  echo Licenses_Used=$licenses_used Total Licenses=$total_licenses
  #licenses_available=$(($total_licenses-$licenses_used))
  if [[ "$total_licenses" =~ ^[0-9]+$ && "$licenses_used" =~ ^[0-9]+$ ]]; then
    licenses_available=$(( total_licenses - licenses_used ))
  else
    echo "Error: non-numeric license count"
  fi
  echo Available Licenses = $licenses_available
  if [ $licenses_available -eq 0 ]; then
    echo "No License available, waiting 60 seconds"
    sleep 60
    iteration=$(($iteration+1))
  fi
done





#[mschille@minos ~]$ /tools/quartus/2025.3/flexlm/lmutil lmstat -c 27009@creon.cv.nrao.edu -f RIVIERA_VHDL_SIMULATION  |grep -i "in use"
#Users of intelqsim:  (Total of 2 licenses issued;  Total of 1 license in use)
#[mschille@minos ~]$ /tools/quartus/2025.3/flexlm/lmutil lmstat -c 27009@creon.cv.nrao.edu -f RIVIERA_VHDL_SIMULATION  |grep -i "in use"|awk '{print $6}'
#2
#[mschille@minos ~]$ /tools/quartus/2025.3/flexlm/lmutil lmstat -c 27009@creon.cv.nrao.edu -f RIVIERA_VHDL_SIMULATION  |grep -i "in use"|awk '{print $11}'
#1
#[mschille@minos ~]$

