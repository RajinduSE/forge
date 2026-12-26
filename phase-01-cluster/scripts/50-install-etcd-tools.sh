#!/usr/bin/env bash
# Installs etcdctl and etcdutl matching the cluster's etcd version,
# plus an `ectl` wrapper that already knows the TLS flags.
# Runs as root ON cp1.
set -euo pipefail

ARCH=$(dpkg --print-architecture)
ETCD_IMAGE=$(awk '/image:/{print $2; exit}' /etc/kubernetes/manifests/etcd.yaml)
# registry.k8s.io/etcd:3.6.5-0  ->  3.6.5
ETCD_VER=$(echo "$ETCD_IMAGE" | sed -E 's/.*:v?([0-9]+\.[0-9]+\.[0-9]+).*/\1/')
echo "==> Cluster runs etcd ${ETCD_VER} (${ETCD_IMAGE})"

cd /tmp
TGZ="etcd-v${ETCD_VER}-linux-${ARCH}.tar.gz"
URL="https://github.com/etcd-io/etcd/releases/download/v${ETCD_VER}"
curl -fsSLO "${URL}/${TGZ}"
curl -fsSLO "${URL}/SHA256SUMS"
grep " ${TGZ}\$" SHA256SUMS | sha256sum -c -
tar -xzf "${TGZ}"
install -m 0755 "etcd-v${ETCD_VER}-linux-${ARCH}/etcdctl" /usr/local/bin/etcdctl
install -m 0755 "etcd-v${ETCD_VER}-linux-${ARCH}/etcdutl" /usr/local/bin/etcdutl

cat >/usr/local/bin/ectl <<'WRAPPER'
#!/usr/bin/env bash
# etcdctl with the kubeadm client certificate. Run with sudo.
exec etcdctl --endpoints=https://127.0.0.1:2379 \
  --cacert=/etc/kubernetes/pki/etcd/ca.crt \
  --cert=/etc/kubernetes/pki/apiserver-etcd-client.crt \
  --key=/etc/kubernetes/pki/apiserver-etcd-client.key "$@"
WRAPPER
chmod 0755 /usr/local/bin/ectl

ectl endpoint status --write-out=table

