#!/usr/bin/env bash
# Prepares ONE Ubuntu 24.04 node for Kubernetes.
# Runs as root on every node (05-prep-all-nodes.sh does this for you).
set -euo pipefail
# shellcheck source=/dev/null
source /home/ubuntu/versions.env
export DEBIAN_FRONTEND=noninteractive

ARCH=$(dpkg --print-architecture)   # amd64 or arm64
cd /tmp

echo "==> 1/7 Disable swap"
swapoff -a
sed -i '/\sswap\s/ s/^#*/#/' /etc/fstab

echo "==> 2/7 Kernel modules and sysctls"
cat >/etc/modules-load.d/k8s.conf <<'MODS'
overlay
br_netfilter
MODS
modprobe overlay
modprobe br_netfilter
cat >/etc/sysctl.d/99-kubernetes.conf <<'SYSCTL'
net.bridge.bridge-nf-call-iptables  = 1
net.bridge.bridge-nf-call-ip6tables = 1
net.ipv4.ip_forward                 = 1
SYSCTL
sysctl --system >/dev/null

echo "==> 3/7 containerd ${CONTAINERD_VERSION}"
CTR_TGZ="containerd-${CONTAINERD_VERSION}-linux-${ARCH}.tar.gz"
CTR_URL="https://github.com/containerd/containerd/releases/download"
curl -fsSLO "${CTR_URL}/v${CONTAINERD_VERSION}/${CTR_TGZ}"
curl -fsSLO "${CTR_URL}/v${CONTAINERD_VERSION}/${CTR_TGZ}.sha256sum"
sha256sum -c "${CTR_TGZ}.sha256sum"
tar -C /usr/local -xzf "${CTR_TGZ}"

cat >/etc/systemd/system/containerd.service <<'UNIT'
[Unit]
Description=containerd container runtime
Documentation=https://containerd.io
After=network.target dbus.service

[Service]
ExecStartPre=-/sbin/modprobe overlay
ExecStart=/usr/local/bin/containerd
Type=notify
Delegate=yes
KillMode=process
Restart=always
RestartSec=5
LimitNPROC=infinity
LimitCORE=infinity
TasksMax=infinity
OOMScoreAdjust=-999

[Install]
WantedBy=multi-user.target
UNIT

echo "==> 4/7 runc ${RUNC_VERSION}"
RUNC_URL="https://github.com/opencontainers/runc/releases/download"
curl -fsSLO "${RUNC_URL}/v${RUNC_VERSION}/runc.${ARCH}"
curl -fsSLO "${RUNC_URL}/v${RUNC_VERSION}/runc.sha256sum"
grep " runc.${ARCH}\$" runc.sha256sum | sha256sum -c -
install -m 0755 "runc.${ARCH}" /usr/local/sbin/runc

echo "==> 5/7 kubeadm, kubelet, kubectl from pkgs.k8s.io (${K8S_MINOR})"
apt-get update -qq
apt-get install -y -qq apt-transport-https ca-certificates curl gpg jq
install -d -m 0755 /etc/apt/keyrings
curl -fsSL "https://pkgs.k8s.io/core:/stable:/${K8S_MINOR}/deb/Release.key" \
  | gpg --dearmor --yes -o /etc/apt/keyrings/kubernetes-apt-keyring.gpg
echo "deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/${K8S_MINOR}/deb/ /" \
  >/etc/apt/sources.list.d/kubernetes.list
apt-get update -qq
apt-get install -y -qq kubelet kubeadm kubectl cri-tools
apt-mark hold kubelet kubeadm kubectl

echo "==> 6/7 containerd config (systemd cgroups, matching pause image)"
K8S_VERSION=$(kubeadm version -o short)
PAUSE_IMAGE=$(kubeadm config images list --kubernetes-version "$K8S_VERSION" \
  | grep '/pause:')
mkdir -p /etc/containerd
cat >/etc/containerd/config.toml <<TOML
version = 3

[plugins.'io.containerd.cri.v1.runtime'.containerd.runtimes.runc]
  runtime_type = 'io.containerd.runc.v2'

[plugins.'io.containerd.cri.v1.runtime'.containerd.runtimes.runc.options]
  SystemdCgroup = true

[plugins.'io.containerd.cri.v1.images'.pinned_images]
  sandbox = '${PAUSE_IMAGE}'
TOML
systemctl daemon-reload
systemctl enable --now containerd
systemctl restart containerd

cat >/etc/crictl.yaml <<'CRICTL'
runtime-endpoint: unix:///run/containerd/containerd.sock
image-endpoint: unix:///run/containerd/containerd.sock
timeout: 10
CRICTL

echo "==> 7/7 Enable kubelet (it restarts in a loop until kubeadm runs: normal)"
systemctl enable --now kubelet

echo
echo "Node $(hostname) ready for kubeadm:"
echo "  containerd: $(/usr/local/bin/containerd --version | awk '{print $3}')"
echo "  runc:       $(/usr/local/sbin/runc --version | head -1 | awk '{print $3}')"
echo "  kubeadm:    ${K8S_VERSION}"
echo "  pause:      ${PAUSE_IMAGE}"
