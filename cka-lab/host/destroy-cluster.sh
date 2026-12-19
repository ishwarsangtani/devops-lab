#!/usr/bin/env bash
# Deletes both lab VMs and their snapshots for good.
set -euo pipefail
read -r -p "Delete VMs controlplane and node01 permanently? [y/N] " a
[[ "$a" == y || "$a" == Y ]] || exit 0
multipass delete --purge controlplane node01
