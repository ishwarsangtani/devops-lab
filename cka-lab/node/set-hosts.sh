#!/usr/bin/env bash
# Usage: set-hosts.sh <controlplane-ip> <node01-ip>   (run as root inside each VM)
# Writes the node names into /etc/hosts and into cloud-init's template so they survive reboots.
set -euo pipefail
CP="$1"; N1="$2"
for f in /etc/hosts /etc/cloud/templates/hosts.debian.tmpl; do
  [[ -f "$f" ]] || continue
  sed -i -E '/[[:space:]](controlplane|node01)([[:space:]]|$)/d' "$f"
  printf '%s controlplane\n%s node01\n' "$CP" "$N1" >> "$f"
done
