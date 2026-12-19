# shellcheck shell=bash
TITLE="CNI: install a network plugin (do this first)"

task_q11() { cat <<EOF
The cluster has no CNI yet, so both nodes are NotReady.

Install and configure a CNI of your choice that meets ALL of these:
 - Pods can talk to each other across nodes
 - NetworkPolicy is enforced
 - installed from manifest files (no Helm)
 - uses the cluster's Pod CIDR 10.244.0.0/16

Manifests downloaded for you in /root/cni:
 Flannel ${FLANNEL_VERSION}:  /root/cni/kube-flannel.yml
 Calico  ${CALICO_VERSION}:   /root/cni/operator-crds.yaml
                         /root/cni/tigera-operator.yaml
                         /root/cni/custom-resources.yaml
EOF
}

setup_q11() {
  mkdir -p /root/cni
  info "Downloading CNI manifests to /root/cni"
  curl -fsSL -o /root/cni/kube-flannel.yml "https://github.com/flannel-io/flannel/releases/download/${FLANNEL_VERSION}/kube-flannel.yml"
  local base="https://raw.githubusercontent.com/projectcalico/calico/${CALICO_VERSION}/manifests"
  curl -fsSL -o /root/cni/operator-crds.yaml    "$base/operator-crds.yaml"
  curl -fsSL -o /root/cni/tigera-operator.yaml  "$base/tigera-operator.yaml"
  curl -fsSL -o /root/cni/custom-resources.yaml "$base/custom-resources.yaml"
  kubectl get nodes
}

check_q11() {
  expect_sh "Flannel is not installed (it cannot enforce NetworkPolicy)" "! kubectl get ns kube-flannel"
  jqk "Calico pool CIDR is 10.244.0.0/16" \
    'any(.spec.calicoNetwork.ipPools[]; .cidr=="10.244.0.0/16")' installation default
  jqk "calico-node is ready on both nodes" '.status.numberReady >= 2 and .status.numberReady == .status.desiredNumberScheduled' \
    -n calico-system ds calico-node
  jqk "both nodes are Ready" \
    '[.items[] | .status.conditions[] | select(.type=="Ready") | .status] | (length>=2 and all(.=="True"))' nodes
  jqk "CoreDNS is running" '.status.readyReplicas >= 1' -n kube-system deploy coredns
}

reset_q11() {
  echo "A CNI cannot be removed cleanly. Restore a snapshot from your Mac instead:"
  echo "  ./host/snapshot.sh restore <name>      (or rebuild: destroy-cluster.sh + build-cluster.sh)"
}
