# shellcheck shell=bash
TITLE="Troubleshoot a broken control plane"

BACKUP_DIR=/var/lib/cka-lab/q14-backup   # never inside /etc/kubernetes/manifests

task_q14() { cat <<'EOF'
After a cluster migration the control plane is broken: kubectl cannot talk
to the API server, and something else is wrong too.

Find and fix every problem so that:
 - kubectl works again
 - kube-apiserver, kube-scheduler, kube-controller-manager and etcd are Running
 - new Pods get scheduled

Tools: crictl ps -a, crictl logs <id>, journalctl -u kubelet,
       /var/log/pods/, /etc/kubernetes/manifests/
EOF
}

setup_q14() {
  local m=/etc/kubernetes/manifests
  mkdir -p "$BACKUP_DIR"
  if [[ ! -f "$BACKUP_DIR/kube-apiserver.yaml" ]]; then
    cp "$m/kube-apiserver.yaml" "$m/kube-scheduler.yaml" "$BACKUP_DIR/"
  fi
  info "Breaking the control plane (backups in $BACKUP_DIR, restore with: lab reset 14)"
  # Fault 1: kube-apiserver points at etcd's peer port (2380) instead of the client port (2379)
  sed -i 's#--etcd-servers=https://127.0.0.1:2379#--etcd-servers=https://127.0.0.1:2380#' "$m/kube-apiserver.yaml"
  # Fault 2: kube-scheduler uses a kubeconfig file that does not exist
  sed -i 's#--kubeconfig=/etc/kubernetes/scheduler.conf#--kubeconfig=/etc/kubernetes/scheduler.config#' "$m/kube-scheduler.yaml"
  grep -q '127.0.0.1:2380' "$m/kube-apiserver.yaml" || die "could not break kube-apiserver.yaml (unexpected format)"
  info "Done. Give the kubelet ~30s to restart the static pods, then start troubleshooting."
}

check_q14() {
  expect "kubectl reaches a healthy API server (/readyz)" kubectl get --raw=/readyz
  local c
  for c in kube-apiserver kube-scheduler kube-controller-manager etcd; do
    jqk "$c is Running and Ready" \
      '.status.phase=="Running" and all(.status.containerStatuses[]; .ready)' -n kube-system pod "$c-controlplane"
  done
  expect "kube-apiserver uses etcd client port 2379" grep -q -- '--etcd-servers=https://127.0.0.1:2379' /etc/kubernetes/manifests/kube-apiserver.yaml
  kubectl delete pod q14-sched-test --ignore-not-found --now >/dev/null 2>&1
  kubectl run q14-sched-test --image=busybox:stable --restart=Never -- sleep 30 >/dev/null 2>&1
  expect "a new Pod gets scheduled" kubectl wait pod/q14-sched-test --for=condition=PodScheduled --timeout=60s
  kubectl delete pod q14-sched-test --ignore-not-found --now >/dev/null 2>&1
}

reset_q14() {
  if [[ -f "$BACKUP_DIR/kube-apiserver.yaml" ]]; then
    cp "$BACKUP_DIR/kube-apiserver.yaml" "$BACKUP_DIR/kube-scheduler.yaml" /etc/kubernetes/manifests/
    rm -rf "$BACKUP_DIR"
    info "Original manifests restored; the API server is back in ~30-60s."
  else
    info "No backup found; nothing to restore."
  fi
}
