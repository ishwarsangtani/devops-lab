# shellcheck shell=bash
TITLE="NetworkPolicy: pick the least permissive"

task_q09() { cat <<'EOF'
There are two Deployments: frontend (namespace frontend) and backend
(namespace backend). Namespace backend already has a deny-all policy.

The folder /root/netpol contains three NetworkPolicy files. Review them and
apply the ONE that allows frontend Pods to reach backend Pods on port 80
while being the least permissive.

Do not modify or delete the existing deny-all policy.
EOF
}

setup_q09() {
  need_cni
  kubectl delete ns frontend backend other --ignore-not-found >/dev/null
  kubectl apply -f - >/dev/null <<'EOF'
apiVersion: v1
kind: Namespace
metadata: {name: frontend}
---
apiVersion: v1
kind: Namespace
metadata: {name: backend}
---
apiVersion: v1
kind: Namespace
metadata: {name: other}
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: frontend, namespace: frontend}
spec:
  selector: {matchLabels: {app: frontend}}
  template:
    metadata: {labels: {app: frontend}}
    spec:
      containers:
      - {name: client, image: "busybox:stable", command: ["sleep", "infinity"]}
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: backend, namespace: backend}
spec:
  selector: {matchLabels: {app: backend}}
  template:
    metadata: {labels: {app: backend}}
    spec:
      containers:
      - {name: web, image: "nginx:stable", ports: [{containerPort: 80}]}
---
apiVersion: v1
kind: Service
metadata: {name: backend-svc, namespace: backend}
spec:
  selector: {app: backend}
  ports: [{port: 80, targetPort: 80}]
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: intruder, namespace: other}
spec:
  selector: {matchLabels: {app: frontend}}
  template:
    metadata: {labels: {app: frontend}}
    spec:
      containers:
      - {name: client, image: "busybox:stable", command: ["sleep", "infinity"]}
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata: {name: deny-all, namespace: backend}
spec:
  podSelector: {}
  policyTypes: [Ingress]
EOF
  mkdir -p /root/netpol
  cat > /root/netpol/netpol-1.yaml <<'EOF'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: policy-a
  namespace: backend
spec:
  podSelector: {}
  policyTypes: [Ingress]
  ingress:
  - {}
EOF
  cat > /root/netpol/netpol-2.yaml <<'EOF'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: policy-b
  namespace: backend
spec:
  podSelector:
    matchLabels: {app: backend}
  policyTypes: [Ingress]
  ingress:
  - from:
    - namespaceSelector:
        matchLabels: {kubernetes.io/metadata.name: frontend}
    - podSelector:
        matchLabels: {app: frontend}
    ports:
    - {protocol: TCP, port: 80}
EOF
  cat > /root/netpol/netpol-3.yaml <<'EOF'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: policy-c
  namespace: backend
spec:
  podSelector:
    matchLabels: {app: backend}
  policyTypes: [Ingress]
  ingress:
  - from:
    - namespaceSelector:
        matchLabels: {kubernetes.io/metadata.name: frontend}
      podSelector:
        matchLabels: {app: frontend}
    ports:
    - {protocol: TCP, port: 80}
EOF
  wait_deploy frontend frontend; wait_deploy backend backend; wait_deploy other intruder
}

check_q09() {
  expect "deny-all is still present" kubectl -n backend get netpol deny-all
  expect "the least permissive policy (policy-c from netpol-3.yaml) is applied" kubectl -n backend get netpol policy-c
  expect_sh "the broader policies (policy-a, policy-b) are not applied" \
    "! kubectl -n backend get netpol policy-a && ! kubectl -n backend get netpol policy-b"
  expect "frontend can reach backend-svc:80" \
    kubectl -n frontend exec deploy/frontend -- wget -qO- -T 3 http://backend-svc.backend
  expect_sh "a pod labelled app=frontend in another namespace is blocked" \
    "! kubectl -n other exec deploy/intruder -- wget -qO- -T 3 http://backend-svc.backend"
}

reset_q09() {
  kubectl delete ns frontend backend other --ignore-not-found --wait=false >/dev/null
  rm -rf /root/netpol
}
