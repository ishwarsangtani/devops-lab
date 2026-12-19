#!/usr/bin/env bash
# kubeadm init on the controlplane VM. Run as root. No CNI is installed on purpose (Question 11).
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Run as root"; exit 1; }
POD_CIDR="${POD_CIDR:-10.244.0.0/16}"   # does not overlap Multipass's 192.168.64.0/24
IP="$(ip -4 route get 1.1.1.1 | awk '{for(i=1;i<=NF;i++) if($i=="src") print $(i+1)}')"

if [[ -f /etc/kubernetes/admin.conf ]]; then
  echo "Control plane already initialised"
else
  kubeadm init --pod-network-cidr="$POD_CIDR" --apiserver-advertise-address="$IP" --node-name controlplane
fi

for home in /root /home/ubuntu; do
  mkdir -p "$home/.kube"
  cp /etc/kubernetes/admin.conf "$home/.kube/config"
done
chown -R ubuntu:ubuntu /home/ubuntu/.kube

# Helm (used by Questions 1 and 3)
if ! command -v helm >/dev/null; then
  curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash
fi

# root SSH key so that "ssh node01" works from controlplane
mkdir -p /root/.ssh && chmod 700 /root/.ssh
[[ -f /root/.ssh/id_ed25519 ]] || ssh-keygen -q -t ed25519 -N '' -f /root/.ssh/id_ed25519
printf 'Host node01 controlplane\n  StrictHostKeyChecking accept-new\n' > /root/.ssh/config

kubectl get nodes
