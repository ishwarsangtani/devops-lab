# shellcheck shell=bash
TITLE="TLS: allow only TLSv1.3"

task_q17() { cat <<'EOF'
The Deployment nginx-static in namespace nginx-static serves HTTPS through
the Service nginx-service. Its nginx config lives in the ConfigMap
nginx-config and currently allows TLSv1.2 and TLSv1.3.

 1. Change the configuration so that ONLY TLSv1.3 is allowed, and make sure
    the running Pods use the new configuration.
 2. On controlplane, add an /etc/hosts entry so that ckaquestion.k8s.local
    resolves to the ClusterIP of nginx-service.
 3. Verify:
      curl -vk --tls-max 1.2 https://ckaquestion.k8s.local   -> must FAIL
      curl -vk --tlsv1.3     https://ckaquestion.k8s.local   -> must work
EOF
}

setup_q17() {
  need_cni
  kubectl delete ns nginx-static --ignore-not-found >/dev/null
  sed -i '/ckaquestion\.k8s\.local/d' /etc/hosts
  ensure_ns nginx-static
  tls_secret nginx-static nginx-tls ckaquestion.k8s.local
  kubectl apply -f - >/dev/null <<'EOF'
apiVersion: v1
kind: ConfigMap
metadata: {name: nginx-config, namespace: nginx-static}
immutable: true
data:
  nginx.conf: |
    events {}
    http {
      server {
        listen 443 ssl;
        server_name ckaquestion.k8s.local;
        ssl_certificate     /etc/nginx/tls/tls.crt;
        ssl_certificate_key /etc/nginx/tls/tls.key;
        ssl_protocols TLSv1.2 TLSv1.3;
        location / {
          return 200 "Hello from nginx-static\n";
        }
      }
    }
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: nginx-static, namespace: nginx-static}
spec:
  replicas: 1
  selector: {matchLabels: {app: nginx-static}}
  template:
    metadata: {labels: {app: nginx-static}}
    spec:
      containers:
      - name: nginx
        image: nginx:stable
        ports: [{containerPort: 443}]
        volumeMounts:
        - {name: config, mountPath: /etc/nginx/nginx.conf, subPath: nginx.conf}
        - {name: tls, mountPath: /etc/nginx/tls, readOnly: true}
      volumes:
      - name: config
        configMap: {name: nginx-config}
      - name: tls
        secret: {secretName: nginx-tls}
---
apiVersion: v1
kind: Service
metadata: {name: nginx-service, namespace: nginx-static}
spec:
  selector: {app: nginx-static}
  ports: [{port: 443, targetPort: 443}]
EOF
  wait_deploy nginx-static nginx-static
}

check_q17() {
  local cm ip
  cm="$(kubectl -n nginx-static get cm nginx-config -o jsonpath='{.data.nginx\.conf}' 2>/dev/null)"
  if grep -qE '^[[:space:]]*ssl_protocols[[:space:]]+TLSv1\.3;' <<<"$cm"; then
    ok "ConfigMap sets ssl_protocols TLSv1.3 only"
  else
    bad "ConfigMap sets ssl_protocols TLSv1.3 only"
  fi
  ip="$(kubectl -n nginx-static get svc nginx-service -o jsonpath='{.spec.clusterIP}' 2>/dev/null)"
  expect_sh "/etc/hosts maps ckaquestion.k8s.local to $ip" "grep -qE '^${ip//./\\.}[[:space:]].*ckaquestion\.k8s\.local' /etc/hosts"
  expect_sh "TLS 1.2 is rejected" "! curl -sk -m 5 --tls-max 1.2 https://ckaquestion.k8s.local"
  expect_sh "TLS 1.3 works" "curl -sk -m 5 --tlsv1.3 https://ckaquestion.k8s.local | grep -q 'Hello from nginx-static'"
}

reset_q17() {
  kubectl delete ns nginx-static --ignore-not-found --wait=false >/dev/null
  sed -i '/ckaquestion\.k8s\.local/d' /etc/hosts
}
