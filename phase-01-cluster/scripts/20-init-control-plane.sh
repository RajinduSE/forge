#!/usr/bin/env bash
# Initialises the control plane on cp1. Runs as root ON cp1.
set -euo pipefail

POD_CIDR=10.244.0.0/16
K8S_VERSION=$(kubeadm version -o short)
NODE_IP=$(hostname -I | awk '{print $1}')

if [ -f /etc/kubernetes/admin.conf ]; then
  echo "Control plane already initialised, skipping kubeadm init."
else
  echo "==> Pulling control plane images for ${K8S_VERSION}"
  kubeadm config images pull --kubernetes-version "$K8S_VERSION"

  echo "==> kubeadm init (advertise ${NODE_IP}, pod CIDR ${POD_CIDR})"
  kubeadm init \
    --kubernetes-version "$K8S_VERSION" \
    --pod-network-cidr "$POD_CIDR" \
    --apiserver-advertise-address "$NODE_IP" \
    --node-name cp1 | tee /root/kubeadm-init.log
fi

echo "==> Giving user 'ubuntu' a kubeconfig"
mkdir -p /home/ubuntu/.kube
cp /etc/kubernetes/admin.conf /home/ubuntu/.kube/config
chown -R ubuntu:ubuntu /home/ubuntu/.kube
chmod 600 /home/ubuntu/.kube/config

echo "Done. Next: install the CNI (30-install-cilium.sh)."

