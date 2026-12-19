# shellcheck shell=bash
TITLE="Gateway API: migrate an Ingress"

task_q03() { cat <<'EOF'
Migrate the existing web application from Ingress to the Gateway API.
Keep HTTPS working.

 1. Create a Gateway named web-gateway (namespace default):
      - gatewayClassName: nginx  (the GatewayClass already exists)
      - hostname gateway.web.k8s.local
      - an HTTPS listener on port 443 that terminates TLS with the
        existing Secret web-tls (the one the Ingress uses today)
 2. Create an HTTPRoute named web-route (namespace default) for hostname
    gateway.web.k8s.local, attached to web-gateway, that sends path / to the
    same backend as the existing Ingress named web.
 3. Delete the Ingress web.
EOF
}

setup_q03() {
  need_cni
  if ! kubectl get crd gateways.gateway.networking.k8s.io >/dev/null 2>&1; then
    info "Installing Gateway API CRDs $GATEWAY_API_VERSION"
    kubectl apply --server-side -f "https://github.com/kubernetes-sigs/gateway-api/releases/download/${GATEWAY_API_VERSION}/standard-install.yaml" >/dev/null
    kubectl wait --for=condition=Established crd/gateways.gateway.networking.k8s.io --timeout=60s >/dev/null
  fi
  kubectl delete httproute web-route --ignore-not-found >/dev/null
  kubectl delete gateway web-gateway --ignore-not-found >/dev/null
  kubectl apply -f - >/dev/null <<'EOF'
apiVersion: gateway.networking.k8s.io/v1
kind: GatewayClass
metadata:
  name: nginx
spec:
  controllerName: gateway.nginx.org/nginx-gateway-controller
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: web
  namespace: default
spec:
  replicas: 1
  selector:
    matchLabels: {app: web}
  template:
    metadata:
      labels: {app: web}
    spec:
      containers:
      - name: web
        image: nginx:stable
        ports: [{containerPort: 80}]
---
apiVersion: v1
kind: Service
metadata:
  name: web
  namespace: default
spec:
  selector: {app: web}
  ports: [{port: 80, targetPort: 80}]
---
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: web
  namespace: default
spec:
  ingressClassName: nginx
  tls:
  - hosts: [gateway.web.k8s.local]
    secretName: web-tls
  rules:
  - host: gateway.web.k8s.local
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: web
            port: {number: 80}
EOF
  tls_secret default web-tls gateway.web.k8s.local
  wait_deploy default web
}

check_q03() {
  jqk "Gateway web-gateway uses GatewayClass nginx" '.spec.gatewayClassName=="nginx"' gateway web-gateway
  jqk "Gateway has an HTTPS listener on 443 for gateway.web.k8s.local" \
    'any(.spec.listeners[]; .protocol=="HTTPS" and .port==443 and .hostname=="gateway.web.k8s.local")' gateway web-gateway
  jqk "HTTPS listener terminates TLS with Secret web-tls" \
    'any(.spec.listeners[]; .protocol=="HTTPS" and ((.tls.mode // "Terminate")=="Terminate") and any(.tls.certificateRefs[]; .name=="web-tls"))' gateway web-gateway
  jqk "HTTPRoute web-route attaches to web-gateway" 'any(.spec.parentRefs[]; .name=="web-gateway")' httproute web-route
  jqk "HTTPRoute hostname is gateway.web.k8s.local" '.spec.hostnames | index("gateway.web.k8s.local") != null' httproute web-route
  jqk "HTTPRoute sends / to service web:80" \
    'any(.spec.rules[]; ((.matches // [{"path":{"value":"/"}}]) | any(.path.value=="/")) and any(.backendRefs[]; .name=="web" and .port==80))' httproute web-route
  expect_sh "Ingress web has been deleted" "! kubectl get ingress web"
}

reset_q03() {
  kubectl delete httproute web-route --ignore-not-found >/dev/null
  kubectl delete gateway web-gateway --ignore-not-found >/dev/null
  kubectl delete ingress web --ignore-not-found >/dev/null
  kubectl delete deploy/web svc/web secret/web-tls --ignore-not-found >/dev/null
}
