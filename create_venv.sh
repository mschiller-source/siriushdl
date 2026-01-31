#!/bin/bash
# note the path to python hard coded here might not be available on your machine!
# if so you can pass the path as a command line argument
echo $#
echo $0
if [ "$#" -eq 0 ]; then
  if [ -f "/usr/bin/python3.12" ]; then
    echo "Assuming we should use /usr/bin/python3.12 as the python version, if you'd prefer another version pass as the first argument"
    PYTHONBIN="/usr/bin/python3.12"
  else
    echo "The default python 3.12 was not found at /usr/bin/python3.12; you must specify a version to use as the first command line argument"
  fi
else
  PYTHONBIN=$1
fi

# create the VCST venv
$PYTHONBIN -m venv /nethome/gitlab-runner/.venv_vcst 
. /nethome/gitlab-runner/.venv_vcst/bin/activate
pip install -r requirements_vcst.txt
pip install -e .
pip install --upgrade pip
pip install -e ./external_ip/dbe_scripts/packages/dbe_ip_utils
cp -f ./sirius_python/sirius_mmap/*.py ./external_ip/dbe_scripts/packages/dbe_ip_utils/src/dbe_ip_utils/dbe_mmap/

# Create the VUNIT venv
$PYTHONBIN -m venv /nethome/gitlab-runner/.venv_vunit
. /nethome/gitlab-runner/.venv_vunit/bin/activate
pip install --upgrade pip
pip install scipy
pip install tk
pip install wheel
pip install pytest
pip install numpy
pip install external_ip/vunit/.
pip install external_ip/cheby/.
pip install -e .
python_name=`find /nethome/gitlab-runner/.venv_vunit/lib/ -depth -maxdepth 1 -type d -name py*`
echo pyt=$python_name
ln -sf $python_name/site-packages/vunit/vhdl .vunit_hdl
exit
