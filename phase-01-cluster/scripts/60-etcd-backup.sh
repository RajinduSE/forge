#!/usr/bin/env bash
# Takes an etcd snapshot. Runs as root ON cp1.
set -euo pipefail

BACKUP_DIR=/var/backups/etcd
mkdir -p "$BACKUP_DIR"
SNAP="${BACKUP_DIR}/snapshot-$(date +%Y%m%d-%H%M%S).db"

ectl snapshot save "$SNAP"
etcdutl snapshot status "$SNAP" --write-out=table
ln -sf "$SNAP" "${BACKUP_DIR}/latest.db"
echo "Saved ${SNAP} (also linked as ${BACKUP_DIR}/latest.db)"

