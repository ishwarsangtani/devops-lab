# shellcheck shell=bash
TITLE="PriorityClass"

task_q06() { cat <<'EOF'
 1. Create a PriorityClass named high-priority for user workloads. Its value
    must be exactly one less than the highest existing user-defined
    PriorityClass (ignore the system-* classes).
 2. Patch the Deployment busybox-logger in namespace priority to use it.
 3. Make sure the rollout finishes.
EOF
}

setup_q06() {
  need_cni
  kubectl delete pc high-priority --ignore-not-found >/dev/null
  ensure_ns priority
  kubectl apply -f - >/dev/null <<'EOF'
apiVersion: scheduling.k8s.io/v1
kind: PriorityClass
metadata: {name: user-low}
value: 1000
description: Batch jobs
---
apiVersion: scheduling.k8s.io/v1
kind: PriorityClass
metadata: {name: user-medium}
value: 50000
description: Normal apps
---
apiVersion: scheduling.k8s.io/v1
kind: PriorityClass
metadata: {name: max-user-priority}
value: 1000000
description: Highest user priority
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: busybox-logger
  namespace: priority
spec:
  replicas: 1
  selector:
    matchLabels: {app: busybox-logger}
  template:
    metadata:
      labels: {app: busybox-logger}
    spec:
      containers:
      - name: logger
        image: busybox:stable
        command: ["sh", "-c", "while true; do date; sleep 10; done"]
EOF
  wait_deploy priority busybox-logger
}

check_q06() {
  jqk "PriorityClass high-priority has value 999999" '.value==999999' pc high-priority
  jqk "busybox-logger uses priorityClassName high-priority" \
    '.spec.template.spec.priorityClassName=="high-priority"' -n priority deploy busybox-logger
  expect "rollout is complete" kubectl -n priority rollout status deploy/busybox-logger --timeout=60s
  jqk "running pod got priority 999999" '[.items[] | select(.status.phase=="Running") | .spec.priority] | index(999999) != null' \
    -n priority pods -l app=busybox-logger
}

reset_q06() {
  kubectl delete ns priority --ignore-not-found --wait=false >/dev/null
  kubectl delete pc high-priority user-low user-medium max-user-priority --ignore-not-found >/dev/null
}
