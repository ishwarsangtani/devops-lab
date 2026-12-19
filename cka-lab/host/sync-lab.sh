#!/usr/bin/env bash
# Copies this lab folder into both VMs at /opt/cka-lab and links /usr/local/bin/lab.
# Re-run after you edit any lab file on your Mac.
set -euo pipefail
LAB_DIR="$(cd "$(dirname "$0")/.." && pwd)"

for vm in controlplane node01; do
  COPYFILE_DISABLE=1 tar -C "$LAB_DIR" --exclude .git -cf - . \
    | multipass exec "$vm" -- sudo bash -c '
        rm -rf /opt/cka-lab && mkdir -p /opt/cka-lab &&
        tar --warning=no-unknown-keyword -C /opt/cka-lab -xf - &&
        find /opt/cka-lab -name "*.sh" -exec chmod +x {} + &&
        ln -sf /opt/cka-lab/lab.sh /usr/local/bin/lab'
  echo "synced -> $vm:/opt/cka-lab"
done
