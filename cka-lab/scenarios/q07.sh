# shellcheck shell=bash
TITLE="Ingress"

task_q07() { cat <<'EOF'
In namespace echo-sound there is a Deployment echoserver listening on port 8080.

 1. Create a Service echo-service in echo-sound that exposes the Deployment
    on port 8080 (targetPort 8080), type NodePort.
 2. Create an Ingress echo in echo-sound (ingressClassName nginx) that sends
    http://example.org/echo to echo-service:8080.
 3. Test it:  curl -H "Host: example.org" "http://<node01-ip>:<ingress-http-nodeport>/echo?msg=hello"
    (the ingress controller's NodePort: kubectl -n ingress-nginx get svc ingress-nginx-controller)
EOF
}

setup_q07() {
  need_cni
  install_ingress_nginx
  kubectl delete ns echo-sound --ignore-not-found >/dev/null
  ensure_ns echo-sound
  kubectl apply -f - >/dev/null <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: echoserver
  namespace: echo-sound
spec:
  replicas: 2
  selector:
    matchLabels: {app: echoserver}
  template:
    metadata:
      labels: {app: echoserver}
    spec:
      containers:
      - name: echoserver
        image: registry.k8s.io/e2e-test-images/agnhost:2.53
        args: ["netexec", "--http-port=8080"]
        ports: [{containerPort: 8080}]
EOF
  wait_deploy echo-sound echoserver
}

check_q07() {
  jqk "Service echo-service is NodePort" '.spec.type=="NodePort"' -n echo-sound svc echo-service
  jqk "Service port 8080 -> targetPort 8080" 'any(.spec.ports[]; .port==8080 and (.targetPort==8080 or .targetPort=="8080"))' -n echo-sound svc echo-service
  jqk "Service has endpoints" '[.items[].endpoints[]?] | length > 0' -n echo-sound endpointslices -l kubernetes.io/service-name=echo-service
  jqk "Ingress echo: host example.org, path /echo -> echo-service:8080" \
    'any(.spec.rules[]; .host=="example.org" and any(.http.paths[]; .path=="/echo" and .backend.service.name=="echo-service" and .backend.service.port.number==8080))' \
    -n echo-sound ingress echo
  local ip np
  ip="$(node_ip node01)"
  np="$(kubectl -n ingress-nginx get svc ingress-nginx-controller -o jsonpath='{.spec.ports[?(@.name=="http")].nodePort}' 2>/dev/null)"
  if [[ -n "$np" ]]; then
    eq "curl through the ingress returns the message" \
      "$(curl -s -m 5 -H 'Host: example.org' "http://$ip:$np/echo?msg=cka-ok")" "cka-ok"
  else
    skip "ingress-nginx not found, functional test skipped"
  fi
}

reset_q07() { kubectl delete ns echo-sound --ignore-not-found --wait=false >/dev/null; }
