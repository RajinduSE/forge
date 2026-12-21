#!/usr/bin/env bash
# Creates the three lab VMs (cp1, w1, w2) with Multipass.
# Run on your HOST from the root of the forge repo.
set -euo pipefail
# shellcheck source=/dev/null
source ./versions.env

CP_CPUS=${CP_CPUS:-2}
CP_MEM=${CP_MEM:-4G}
WK_CPUS=${WK_CPUS:-2}
WK_MEM=${WK_MEM:-3G}
DISK=${DISK:-20G}

launch() {
  local name=$1 cpus=$2 mem=$3
  if multipass info "$name" >/dev/null 2>&1; then
    echo "VM $name already exists, skipping"
  else
    echo "==> Launching $name (${cpus} CPU, ${mem} RAM, ${DISK} disk)"
    multipass launch "$UBUNTU_IMAGE" --name "$name" \
      --cpus "$cpus" --memory "$mem" --disk "$DISK"
  fi
}

launch cp1 "$CP_CPUS" "$CP_MEM"
launch w1 "$WK_CPUS" "$WK_MEM"
launch w2 "$WK_CPUS" "$WK_MEM"

multipass list

