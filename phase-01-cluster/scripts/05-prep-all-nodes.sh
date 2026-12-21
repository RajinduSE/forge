#!/usr/bin/env bash
# Copies versions.env and the node-prep script to every VM and runs it.
# Run on your HOST from the root of the forge repo.
set -euo pipefail

for node in cp1 w1 w2; do
  echo "==================== $node ===================="
  multipass transfer versions.env "$node":/home/ubuntu/versions.env
  multipass transfer phase-01-cluster/scripts/10-node-prep.sh \
    "$node":/home/ubuntu/10-node-prep.sh
  multipass exec "$node" -- sudo bash /home/ubuntu/10-node-prep.sh
done

echo "All nodes prepared."

