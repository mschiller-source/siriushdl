#!/bin/bash
# Run once when the dev container is created (postCreateCommand in devcontainer.json).
# Sets the checkout up the way the CI jobs do (.gitlab-ci.yml), so the run_*.py scripts work
# right away. Safe to run again by hand, e.g. after pulling new submodule commits.
cd "$(dirname "$0")/.."

# Needs the host's SSH agent or Git credentials, which VS Code passes into the container
if ! git submodule update --init --recursive; then
    echo "Could not fetch the submodules; fix Git access and run .devcontainer/post-create.sh again" >&2
fi

# No-op when the image already has these versions
pip install --quiet --upgrade -r requirements_ci.txt
pip install --quiet -e .

utils=external_ip/dbe_scripts/packages/dbe_ip_utils
if [ -d "$utils" ]; then
    pip install --quiet -e "./$utils"
    cp -f sirius_python/sirius_mmap/*.py "$utils/src/dbe_ip_utils/dbe_mmap/"
fi

fpga-env-check || true
