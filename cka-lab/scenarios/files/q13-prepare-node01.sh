#!/usr/bin/env bash
# Runs ON node01 (as root). Installs Docker and builds /root/cri-dockerd.deb from the
# official cri-dockerd release, so the task matches the exam ("install the .deb").
set -euo pipefail
VER="${CRI_DOCKERD_VERSION:-0.4.11}"
ARCH="$(dpkg --print-architecture)"   # amd64 or arm64
export DEBIAN_FRONTEND=noninteractive

# Docker must not rewrite iptables on a Kubernetes node (it would set FORWARD to DROP).
mkdir -p /etc/docker
[[ -f /etc/docker/daemon.json ]] || echo '{ "iptables": false, "ip-masq": false }' > /etc/docker/daemon.json
dpkg -s docker.io >/dev/null 2>&1 || apt-get install -y -q docker.io

# Remove a previous attempt
systemctl disable --now cri-docker.service cri-docker.socket >/dev/null 2>&1 || true
dpkg -r cri-dockerd >/dev/null 2>&1 || true

tmp="$(mktemp -d)"
curl -fsSL -o "$tmp/cri.tgz" \
  "https://github.com/Mirantis/cri-dockerd/releases/download/v${VER}/cri-dockerd-${VER}.${ARCH}.tgz"
tar -C "$tmp" -xzf "$tmp/cri.tgz"
pkg="$tmp/pkg"
mkdir -p "$pkg/DEBIAN" "$pkg/usr/bin" "$pkg/lib/systemd/system"
install -m 0755 "$tmp/cri-dockerd/cri-dockerd" "$pkg/usr/bin/cri-dockerd"
for u in cri-docker.service cri-docker.socket; do
  curl -fsSL -o "$pkg/lib/systemd/system/$u" \
    "https://raw.githubusercontent.com/Mirantis/cri-dockerd/v${VER}/packaging/systemd/$u"
done
cat > "$pkg/DEBIAN/control" <<EOF
Package: cri-dockerd
Version: ${VER}
Architecture: ${ARCH}
Maintainer: CKA Lab <lab@localhost>
Depends: docker.io | docker-ce
Description: CRI shim for Docker Engine (repackaged for the CKA practice lab)
EOF
dpkg-deb --root-owner-group --build "$pkg" /root/cri-dockerd.deb >/dev/null
rm -rf "$tmp"

# Start from values that differ from the task, so the task is not already done.
rm -f /etc/sysctl.d/99-cri-dockerd.conf /etc/sysctl.d/99-cka*.conf
sysctl -qw net.ipv6.conf.all.forwarding=0 || true
sysctl -qw net.netfilter.nf_conntrack_max=65536 || true

echo "Ready: /root/cri-dockerd.deb on node01"
