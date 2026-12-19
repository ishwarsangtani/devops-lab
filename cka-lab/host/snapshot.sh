#!/usr/bin/env bash
# Save or restore a snapshot of both VMs, so you can go back to a clean cluster.
#   ./host/snapshot.sh save  <name>     e.g. save cni-ready
#   ./host/snapshot.sh restore <name>
#   ./host/snapshot.sh list
# Multipass can only snapshot stopped VMs, so both are stopped and started again.
set -euo pipefail
action="${1:-}"; name="${2:-}"
VMS=(controlplane node01)

case "$action" in
  save|restore) [[ -n "$name" ]] || { echo "usage: $0 $action <name>"; exit 1; } ;;
  list) multipass list --snapshots; exit 0 ;;
  *) echo "usage: $0 {save|restore|list} [name]"; exit 1 ;;
esac

multipass stop "${VMS[@]}"
for vm in "${VMS[@]}"; do
  if [[ "$action" == save ]]; then
    multipass snapshot "$vm" --name "$name"
  else
    multipass restore --destructive "$vm.$name"
  fi
done
multipass start "${VMS[@]}"
echo "$action '$name' done. The API server needs ~1 minute after start."
