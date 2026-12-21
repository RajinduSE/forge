#!/usr/bin/env bash
# Joins w1 and w2 to the cluster.
# Run on your HOST from the root of the forge repo.
set -euo pipefail

JOIN_CMD=$(multipass exec cp1 -- sudo kubeadm token create --print-join-command)

for node in w1 w2; do
  if multipass exec "$node" -- test -f /etc/kubernetes/kubelet.conf; then
    echo "$node already joined, skipping"
    continue
  fi
  echo "==> Joining $node"
  # The join command must be split into words, so no quotes here.
  # shellcheck disable=SC2086
  multipass exec "$node" -- sudo $JOIN_CMD --node-name "$node"
done

multipass exec cp1 -- kubectl get nodes -o wide

