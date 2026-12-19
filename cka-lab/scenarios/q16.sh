# shellcheck shell=bash
TITLE="NodePort Service"

task_q16() { cat <<'EOF'
In namespace spline-reticulator there is a Deployment front-end.

 1. Reconfigure the Deployment so its container nginx exposes port 80/tcp
    (name the port http).
 2. Create a Service named front-end-svc that exposes container port 80 of
    the Pods, type NodePort, using nodePort 30080.
 3. Test: curl http://<node01-ip>:30080 returns the nginx welcome page.
EOF
}

setup_q16() {
  need_cni
  kubectl delete ns spline-reticulator --ignore-not-found >/dev/null
  ensure_ns spline-reticulator
  kubectl apply -f - >/dev/null <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata: {name: front-end, namespace: spline-reticulator}
spec:
  replicas: 2
  selector: {matchLabels: {app: front-end}}
  template:
    metadata: {labels: {app: front-end}}
    spec:
      containers:
      - name: nginx
        image: nginx:stable
EOF
  wait_deploy spline-reticulator front-end
}

check_q16() {
  jqk "container nginx exposes 80/TCP named http" \
    'any(.spec.template.spec.containers[] | select(.name=="nginx") | .ports[]?; .containerPort==80 and ((.protocol // "TCP")=="TCP") and .name=="http")' \
    -n spline-reticulator deploy front-end
  jqk "Service front-end-svc is NodePort on 30080 -> 80" \
    '.spec.type=="NodePort" and any(.spec.ports[]; .nodePort==30080 and (.targetPort==80 or .targetPort=="http"))' \
    -n spline-reticulator svc front-end-svc
  jqk "Service selects the front-end Pods (has endpoints)" '[.items[].endpoints[]?] | length > 0' \
    -n spline-reticulator endpointslices -l kubernetes.io/service-name=front-end-svc
  expect_sh "curl node01:30080 returns the nginx page" "curl -s -m 5 http://$(node_ip node01):30080 | grep -q 'Welcome to nginx'"
}

reset_q16() { kubectl delete ns spline-reticulator --ignore-not-found --wait=false >/dev/null; }
