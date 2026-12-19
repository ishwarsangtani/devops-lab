# shellcheck shell=bash
TITLE="cri-dockerd (on node01)"

task_q13() { cat <<'EOF'
Work on node01 (ssh node01). Prepare it to use Docker as a container runtime.

 1. Install the Debian package /root/cri-dockerd.deb with dpkg.
 2. Enable and start the cri-docker service.
 3. Configure these kernel parameters so they persist across reboots and
    are active now:
      net.bridge.bridge-nf-call-iptables = 1
      net.ipv6.conf.all.forwarding       = 1
      net.ipv4.ip_forward                = 1
      net.netfilter.nf_conntrack_max     = 131072
EOF
}

setup_q13() {
  info "Preparing node01 (installs docker.io and builds /root/cri-dockerd.deb there)"
  on_node01 "CRI_DOCKERD_VERSION=$CRI_DOCKERD_VERSION bash /opt/cka-lab/scenarios/files/q13-prepare-node01.sh"
}

check_q13() {
  expect "package cri-dockerd is installed on node01" \
    on_node01 "dpkg-query -W -f='\${Status}' cri-dockerd | grep -q 'install ok installed'"
  expect "cri-docker.service is enabled" on_node01 "systemctl is-enabled cri-docker.service"
  expect "cri-docker.service is active" on_node01 "systemctl is-active cri-docker.service"
  expect "the CRI socket /run/cri-dockerd.sock exists" on_node01 "test -S /run/cri-dockerd.sock"
  local kv key val
  for kv in net.bridge.bridge-nf-call-iptables=1 net.ipv6.conf.all.forwarding=1 net.ipv4.ip_forward=1 net.netfilter.nf_conntrack_max=131072; do
    key="${kv%%=*}"; val="${kv#*=}"
    eq "$key is $val now" "$(on_node01 "sysctl -n $key" 2>/dev/null)" "$val"
    expect "$key = $val is persisted in /etc/sysctl.conf or /etc/sysctl.d/" \
      on_node01 "grep -rhsE '^[[:space:]]*${key//./\\.}[[:space:]]*=[[:space:]]*${val}[[:space:]]*\$' /etc/sysctl.conf /etc/sysctl.d/"
  done
}

reset_q13() {
  on_node01 'systemctl disable --now cri-docker.service cri-docker.socket >/dev/null 2>&1; dpkg -r cri-dockerd >/dev/null 2>&1; true'
}
