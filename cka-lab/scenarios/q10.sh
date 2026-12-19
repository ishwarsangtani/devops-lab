# shellcheck shell=bash
TITLE="HorizontalPodAutoscaler"

task_q10() { cat <<'EOF'
Create a HorizontalPodAutoscaler named apache-server in namespace autoscale
for the existing Deployment apache-server:
 - target 50% CPU utilisation per Pod
 - minimum 1 Pod, maximum 4 Pods
 - downscale stabilization window of 30 seconds
EOF
}

setup_q10() {
  need_cni
  if ! kubectl -n kube-system get deploy metrics-server >/dev/null 2>&1; then
    info "Installing metrics-server $METRICS_SERVER_VERSION (with --kubelet-insecure-tls for the lab)"
    kubectl apply -f "https://github.com/kubernetes-sigs/metrics-server/releases/download/${METRICS_SERVER_VERSION}/components.yaml" >/dev/null
    kubectl -n kube-system patch deploy metrics-server --type=json \
      -p '[{"op":"add","path":"/spec/template/spec/containers/0/args/-","value":"--kubelet-insecure-tls"}]' >/dev/null
  fi
  wait_deploy kube-system metrics-server
  kubectl delete ns autoscale --ignore-not-found >/dev/null
  ensure_ns autoscale
  kubectl apply -f - >/dev/null <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata: {name: apache-server, namespace: autoscale}
spec:
  replicas: 1
  selector: {matchLabels: {app: apache-server}}
  template:
    metadata: {labels: {app: apache-server}}
    spec:
      containers:
      - name: httpd
        image: httpd:2.4
        ports: [{containerPort: 80}]
        resources:
          requests: {cpu: 100m, memory: 64Mi}
          limits: {cpu: 200m, memory: 128Mi}
---
apiVersion: v1
kind: Service
metadata: {name: apache-server, namespace: autoscale}
spec:
  selector: {app: apache-server}
  ports: [{port: 80}]
EOF
  wait_deploy autoscale apache-server
}

check_q10() {
  jqk "HPA targets Deployment apache-server" \
    '.spec.scaleTargetRef.kind=="Deployment" and .spec.scaleTargetRef.name=="apache-server"' -n autoscale hpa apache-server
  jqk "minReplicas 1, maxReplicas 4" '(.spec.minReplicas // 1)==1 and .spec.maxReplicas==4' -n autoscale hpa apache-server
  jqk "CPU target is 50% utilisation" \
    'any(.spec.metrics[]; .type=="Resource" and .resource.name=="cpu" and .resource.target.averageUtilization==50)' -n autoscale hpa apache-server
  jqk "scaleDown stabilizationWindowSeconds is 30" '.spec.behavior.scaleDown.stabilizationWindowSeconds==30' -n autoscale hpa apache-server
  jqk "HPA can read CPU metrics (may take ~1 min after creation)" \
    '.status.currentMetrics[0].resource.current.averageUtilization != null' -n autoscale hpa apache-server
}

reset_q10() { kubectl delete ns autoscale --ignore-not-found --wait=false >/dev/null; }
