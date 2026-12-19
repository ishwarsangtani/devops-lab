# shellcheck shell=bash
TITLE="Resource requests: share a node between 3 pods"

task_q04() { cat <<'EOF'
You manage a WordPress application (Deployment wordpress, namespace default).
Some of its 3 Pods are Pending because their resource requests are too high.

 1. Scale the Deployment wordpress down to 0 replicas.
 2. Edit it so the resources of node01 are divided evenly across all 3 Pods:
      - give every Pod a fair and equal share of CPU and memory requests
      - leave enough overhead so node01 stays stable
      - the init container and the main container must use exactly the
        same requests
 3. Scale it back to 3 replicas and make sure all 3 Pods are Running.
EOF
}

setup_q04() {
  need_cni
  kubectl delete deploy wordpress --ignore-not-found >/dev/null
  kubectl apply -f - >/dev/null <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: wordpress
  namespace: default
spec:
  replicas: 3
  selector:
    matchLabels: {app: wordpress}
  template:
    metadata:
      labels: {app: wordpress}
    spec:
      initContainers:
      - name: init-wordpress
        image: busybox:stable
        command: ["sh", "-c", "echo preparing; sleep 2"]
        resources:
          requests: {cpu: "1", memory: 1500Mi}
      containers:
      - name: wordpress
        image: nginx:stable
        resources:
          requests: {cpu: "1", memory: 1500Mi}
EOF
  info "Waiting a moment so you can see the Pending pods..."
  sleep 10
  kubectl get pods -l app=wordpress -o wide
}

check_q04() {
  jqk "Deployment wordpress wants 3 replicas" '.spec.replicas==3' deploy wordpress
  jqk "3 replicas are ready" '.status.readyReplicas==3' deploy wordpress
  jqk "main container has CPU and memory requests" \
    '.spec.template.spec.containers[0].resources.requests | (.cpu != null and .memory != null)' deploy wordpress
  jqk "init container requests are identical to the main container" \
    '.spec.template.spec.initContainers[0].resources.requests == .spec.template.spec.containers[0].resources.requests' deploy wordpress
  expect_sh "no wordpress pod is Pending" "! kubectl get pods -l app=wordpress --no-headers | grep -q Pending"
}

reset_q04() { kubectl delete deploy wordpress --ignore-not-found >/dev/null; }
