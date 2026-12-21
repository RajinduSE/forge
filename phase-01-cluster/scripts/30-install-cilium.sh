#!/usr/bin/env bash
# Installs the Cilium CLI and Cilium as the cluster CNI.
# Runs as user 'ubuntu' ON cp1 (uses ~/.kube/config).
set -euo pipefail
# shellcheck source=/dev/null
source /home/ubuntu/versions.env

if [ "$(uname -m)" = "aarch64" ]; then
  CLI_ARCH=arm64
else
  CLI_ARCH=amd64
fi

if [ -z "${CILIUM_CLI_VERSION:-}" ]; then
  CILIUM_CLI_VERSION=$(curl -fsSL \
    https://raw.githubusercontent.com/cilium/cilium-cli/main/stable.txt)
fi
echo "==> Cilium CLI ${CILIUM_CLI_VERSION}"

cd /tmp
CLI_TGZ="cilium-linux-${CLI_ARCH}.tar.gz"
CLI_URL="https://github.com/cilium/cilium-cli/releases/download/${CILIUM_CLI_VERSION}"
curl -fsSLO "${CLI_URL}/${CLI_TGZ}"
curl -fsSLO "${CLI_URL}/${CLI_TGZ}.sha256sum"
sha256sum --check "${CLI_TGZ}.sha256sum"
sudo tar -xzf "${CLI_TGZ}" -C /usr/local/bin

VERSION_ARGS=()
if [ -n "${CILIUM_VERSION:-}" ]; then
  VERSION_ARGS=(--version "$CILIUM_VERSION")
fi

echo "==> Installing Cilium (IPAM from node podCIDRs)"
cilium install "${VERSION_ARGS[@]}" --set ipam.mode=kubernetes
cilium status --wait

echo
echo "Record these in versions.env so rebuilds are identical:"
cilium version

