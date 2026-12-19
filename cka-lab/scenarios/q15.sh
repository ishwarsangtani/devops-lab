# shellcheck shell=bash
TITLE="Taints and tolerations"

task_q15() { cat <<'EOF'
 1. Add a taint to node01 so that Pods without a matching toleration are not
    scheduled on it:  key PERMISSION, value granted, effect NoSchedule.
 2. Create a Pod named nginx (image nginx:stable, namespace default) that
    tolerates this taint and runs on node01.

IMPORTANT for this lab: run "lab reset 15" afterwards. controlplane is also
tainted, so while node01 is tainted no other workload can be scheduled.
EOF
}

setup_q15() {
  need_cni
  kubectl delete pod nginx --ignore-not-found >/dev/null
  kubectl taint node node01 PERMISSION- >/dev/null 2>&1 || true
  kubectl describe node node01 | grep -i taints
}

check_q15() {
  jqk "node01 has taint PERMISSION=granted:NoSchedule" \
    'any(.spec.taints[]?; .key=="PERMISSION" and .value=="granted" and .effect=="NoSchedule")' node node01
  jqk "Pod nginx tolerates the taint" \
    'any(.spec.tolerations[]?; .key=="PERMISSION" and .effect=="NoSchedule" and ((.operator=="Exists") or (.value=="granted")))' pod nginx
  jqk "Pod nginx is Running on node01" '.status.phase=="Running" and .spec.nodeName=="node01"' pod nginx
}

reset_q15() {
  kubectl delete pod nginx --ignore-not-found >/dev/null
  kubectl taint node node01 PERMISSION- >/dev/null 2>&1 || true
}
