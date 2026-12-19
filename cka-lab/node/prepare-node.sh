#!/usr/bin/env bash
# Installs containerd + kubeadm/kubelet/kubectl on an Ubuntu VM. Run as root on every node.
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Run as root"; exit 1; }
K8S_MINOR="${K8S_MINOR:-v1.35}"
export DEBIAN_FRONTEND=noninteractive

# 1. Kernel prerequisites
swapoff -a
sed -i -E '/[[:space:]]swap[[:space:]]/ s/^#*/#/' /etc/fstab
cat >/etc/modules-load.d/k8s.conf <<EOF
overlay
br_netfilter
EOF
modprobe overlay
modprobe br_netfilter
cat >/etc/sysctl.d/k8s.conf <<EOF
net.bridge.bridge-nf-call-iptables  = 1
net.bridge.bridge-nf-call-ip6tables = 1
net.ipv4.ip_forward                 = 1
EOF
sysctl --system >/dev/null

# 2. containerd with the systemd cgroup driver
apt-get update -q
apt-get install -y -q containerd apt-transport-https ca-certificates curl gpg jq openssl bash-completion vim
mkdir -p /etc/containerd
if [[ ! -f /etc/containerd/.cka-lab ]]; then
  containerd config default > /etc/containerd/config.toml
  sed -i 's/SystemdCgroup = false/SystemdCgroup = true/' /etc/containerd/config.toml
  touch /etc/containerd/.cka-lab
fi
grep -q 'SystemdCgroup = true' /etc/containerd/config.toml \
  || echo "WARNING: could not set SystemdCgroup = true in /etc/containerd/config.toml; set it by hand."
systemctl restart containerd
systemctl enable containerd >/dev/null

cat >/etc/crictl.yaml <<EOF
runtime-endpoint: unix:///run/containerd/containerd.sock
image-endpoint: unix:///run/containerd/containerd.sock
timeout: 10
EOF

# 3. Kubernetes packages from pkgs.k8s.io
mkdir -p /etc/apt/keyrings
curl -fsSL "https://pkgs.k8s.io/core:/stable:/${K8S_MINOR}/deb/Release.key" \
  | gpg --dearmor --yes -o /etc/apt/keyrings/kubernetes-apt-keyring.gpg
echo "deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/${K8S_MINOR}/deb/ /" \
  > /etc/apt/sources.list.d/kubernetes.list
apt-get update -q
apt-get install -y -q kubelet kubeadm kubectl
apt-mark hold kubelet kubeadm kubectl >/dev/null
systemctl enable --now kubelet >/dev/null

# 4. Exam-style shell: alias k, completion, 2-space vim
for rc in /root/.bashrc /home/ubuntu/.bashrc; do
  grep -q '# cka-lab' "$rc" 2>/dev/null && continue
  cat >>"$rc" <<'EOF'
# cka-lab
source <(kubectl completion bash)
alias k=kubectl
complete -o default -F __start_kubectl k
export do="--dry-run=client -o yaml"
export now="--force --grace-period 0"
EOF
done
for home in /root /home/ubuntu; do
  printf 'set expandtab tabstop=2 shiftwidth=2 autoindent\n' > "$home/.vimrc"
done
chown ubuntu:ubuntu /home/ubuntu/.vimrc

echo "Node prepared: $(kubeadm version -o short)"
