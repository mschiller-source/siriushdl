#!/bin/bash
# note the path to python hard coded here might not be available on your machine!
# if so you can pass the path as a command line argument
echo $#
echo $1
echo $2
PYTHONBIN=$1
if [ ! -f "$PYTHONBIN" ]; then
  echo "The specified python binary $PYTHONBIN does not exist!"
  exit 1
fi

# create the VCST venv
if [ -d "/nethome/gitlab-runner/pyenv/$2/.venv_vcst" ]; then
  echo "Found existing venv at /nethome/gitlab-runner/pyenv/$2/.venv_vcst"
  echo "Skipping creation of VCST venv."
else
  mkdir -p /nethome/gitlab-runner/pyenv/$2
  $PYTHONBIN -m venv /nethome/gitlab-runner/pyenv/$2/.venv_vcst 
  . /nethome/gitlab-runner/pyenv/$2/.venv_vcst/bin/activate
  pip install -r requirements_vcst.txt
  pip install -e .
  pip install --upgrade pip
  pip install -e ./external_ip/dbe_scripts/packages/dbe_ip_utils
  cp -f ./sirius_python/sirius_mmap/*.py ./external_ip/dbe_scripts/packages/dbe_ip_utils/src/dbe_ip_utils/dbe_mmap/
fi

# Create the VUNIT venv
if [ -d "/nethome/gitlab-runner/pyenv/$2/.venv_vunit" ]; then
  echo "Found existing venv at /nethome/gitlab-runner/pyenv/$2/.venv_vunit"
  echo "Skipping creation of VUNIT venv."
else
  mkdir -p /nethome/gitlab-runner/pyenv/$2
  $PYTHONBIN -m venv /nethome/gitlab-runner/pyenv/$2/.venv_vunit
  . /nethome/gitlab-runner/pyenv/$2/.venv_vunit/bin/activate
  pip install --upgrade pip
  pip install scipy
  pip install tk
  pip install wheel
  pip install pytest
  pip install numpy
  pip install external_ip/vunit/.
  pip install external_ip/cheby/.
  pip install -e .
  #python_name=`find /nethome/gitlab-runner/pyenv/$2/.venv_vunit/lib/ -depth -maxdepth 1 -type d -name py*`
  #echo pyt=$python_name
  #ln -sf $python_name/site-packages/vunit/vhdl .vunit_hdl
fi
