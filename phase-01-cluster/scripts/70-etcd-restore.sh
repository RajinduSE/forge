#!/usr/bin/env bash
# Restores etcd on a single-control-plane kubeadm cluster from a snapshot.
# Runs as root ON cp1. Usage: sudo bash 70-etcd-restore.sh [snapshot.db]
set -euo pipefail

SNAP=$(readlink -f "${1:-/var/backups/etcd/latest.db}")
NODE_NAME=cp1
NODE_IP=$(hostname -I | awk '{print $1}')
STAMP=$(date +%s)
MANIFESTS=/etc/kubernetes/manifests
PARKED=/etc/kubernetes/manifests-parked
COMPONENTS=(etcd kube-apiserver kube-controller-manager kube-scheduler)

[ -f "$SNAP" ] || { echo "Snapshot $SNAP not found"; exit 1; }
echo "==> Restoring from ${SNAP}"

echo "==> 1/5 Stop control plane by parking its static pod manifests"
mkdir -p "$PARKED"
for c in "${COMPONENTS[@]}"; do
  mv "${MANIFESTS}/${c}.yaml" "${PARKED}/"
done
for c in "${COMPONENTS[@]}"; do
  for _ in $(seq 1 60); do
    if [ -z "$(crictl ps -q --name "^${c}\$")" ]; then break; fi
    sleep 2
  done
  echo "    ${c} stopped"
done

echo "==> 2/5 Restore snapshot into a fresh data directory"
etcdutl snapshot restore "$SNAP" \
  --name "$NODE_NAME" \
  --initial-cluster "${NODE_NAME}=https://${NODE_IP}:2380" \
  --initial-advertise-peer-urls "https://${NODE_IP}:2380" \
  --bump-revision 1000000000 --mark-compacted \
  --data-dir "/var/lib/etcd-restore-${STAMP}"

echo "==> 3/5 Swap data directories (old one kept for forensics)"
mv /var/lib/etcd "/var/lib/etcd-before-restore-${STAMP}"
mv "/var/lib/etcd-restore-${STAMP}" /var/lib/etcd

echo "==> 4/5 Start control plane again"
for c in "${COMPONENTS[@]}"; do
  mv "${PARKED}/${c}.yaml" "${MANIFESTS}/"
done
until kubectl --kubeconfig /etc/kubernetes/admin.conf get --raw /readyz \
  >/dev/null 2>&1; do
  echo "    waiting for API server..."
  sleep 5
done

echo "==> 5/5 Restart kubelet on this node"
systemctl restart kubelet
echo
echo "Restore complete. Now restart kubelet on the workers (from your host):"
echo "  for n in w1 w2; do multipass exec \$n -- sudo systemctl restart kubelet; done"

