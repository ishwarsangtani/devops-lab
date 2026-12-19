# shellcheck shell=bash
TITLE="StorageClass"

task_q05() { cat <<'EOF'
 1. Create a StorageClass named low-latency that uses the existing
    provisioner rancher.io/local-path.
 2. Set its VolumeBindingMode to WaitForFirstConsumer.
 3. Make it the default StorageClass. It must be the ONLY default.
Do not modify any existing Deployments or PersistentVolumeClaims.
EOF
}

setup_q05() {
  need_cni
  install_local_path
  kubectl delete sc low-latency --ignore-not-found >/dev/null
  kubectl annotate sc local-path storageclass.kubernetes.io/is-default-class=true --overwrite >/dev/null
  kubectl get sc
}

check_q05() {
  jqk "StorageClass low-latency uses rancher.io/local-path" '.provisioner=="rancher.io/local-path"' sc low-latency
  jqk "volumeBindingMode is WaitForFirstConsumer" '.volumeBindingMode=="WaitForFirstConsumer"' sc low-latency
  jqk "low-latency is marked default" '.metadata.annotations["storageclass.kubernetes.io/is-default-class"]=="true"' sc low-latency
  jqk "it is the only default StorageClass" \
    '[.items[] | select(.metadata.annotations["storageclass.kubernetes.io/is-default-class"]=="true")] | length==1' sc
}

reset_q05() {
  kubectl delete sc low-latency --ignore-not-found >/dev/null
  kubectl annotate sc local-path storageclass.kubernetes.io/is-default-class- >/dev/null 2>&1 || true
}
