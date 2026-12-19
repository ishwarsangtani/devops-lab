#!/usr/bin/env bash
# Builds the 2-node CKA practice cluster (controlplane + node01) with Multipass.
# Run on your Mac, from anywhere:   ./host/build-cluster.sh
# Safe to re-run: finished steps are skipped.
set -euo pipefail

LAB_DIR="$(cd "$(dirname "$0")/.." && pwd)"
IMAGE="${IMAGE:-24.04}"        # Ubuntu release
CPUS="${CPUS:-2}"
MEM="${MEM:-4G}"
DISK="${DISK:-20G}"
K8S_MINOR="${K8S_MINOR:-v1.35}" # Kubernetes minor version (match your exam's version)
VMS=(controlplane node01)

say() { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }

command -v multipass >/dev/null || { echo "Multipass not found. Install it: brew install --cask multipass"; exit 1; }

for vm in "${VMS[@]}"; do
  if multipass info "$vm" >/dev/null 2>&1; then
    say "$vm already exists"
  else
    say "Launching $vm ($CPUS CPU, $MEM RAM, $DISK disk, Ubuntu $IMAGE)"
    multipass launch "$IMAGE" --name "$vm" --cpus "$CPUS" --memory "$MEM" --disk "$DISK"
  fi
done

say "Copying lab files to both VMs (/opt/cka-lab)"
"$LAB_DIR/host/sync-lab.sh"

ip_of() { multipass info "$1" | awk '/IPv4/{print $2; exit}'; }
CP_IP="$(ip_of controlplane)"
N1_IP="$(ip_of node01)"
say "controlplane=$CP_IP  node01=$N1_IP"

for vm in "${VMS[@]}"; do
  say "Preparing $vm (containerd, kubeadm, kubelet, kubectl $K8S_MINOR)"
  multipass exec "$vm" -- sudo bash /opt/cka-lab/node/set-hosts.sh "$CP_IP" "$N1_IP"
  multipass exec "$vm" -- sudo env K8S_MINOR="$K8S_MINOR" bash /opt/cka-lab/node/prepare-node.sh
done

say "Initialising the control plane (kubeadm init)"
multipass exec controlplane -- sudo bash /opt/cka-lab/node/init-controlplane.sh

if multipass exec node01 -- sudo test -f /etc/kubernetes/kubelet.conf; then
  say "node01 already joined"
else
  say "Joining node01 to the cluster"
  JOIN="$(multipass exec controlplane -- sudo kubeadm token create --print-join-command)"
  # shellcheck disable=SC2086  # the join command must be word-split
  multipass exec node01 -- sudo $JOIN
fi

say "Allowing 'ssh node01' as root from controlplane (like the exam)"
PUB="$(multipass exec controlplane -- sudo cat /root/.ssh/id_ed25519.pub)"
multipass exec node01 -- sudo bash -c "mkdir -p /root/.ssh && chmod 700 /root/.ssh && touch /root/.ssh/authorized_keys && (grep -qF '$PUB' /root/.ssh/authorized_keys || echo '$PUB' >> /root/.ssh/authorized_keys)"

say "Done. Nodes stay NotReady until you install a CNI (Question 11)."
multipass exec controlplane -- sudo kubectl get nodes -o wide
cat <<EOF

Next:
  multipass shell controlplane
  sudo -i
  lab list
  lab setup 11      # start with the CNI question, then snapshot (see README.md)
EOF
