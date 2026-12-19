# shellcheck shell=bash
TITLE="Sidecar container for logs"

task_q02() { cat <<'EOF'
The Deployment synergy-deployment (namespace default) writes logs to
/var/log/synergy-deployment.log inside its container, but nobody can read them.

Add a sidecar container to the existing Deployment:
 - name: sidecar
 - image: busybox:stable
 - command: /bin/sh -c "tail -n+1 -f /var/log/synergy-deployment.log"
Use a volume mounted at /var/log so the log file is available to the sidecar.
Do not change the existing container other than adding the volume mount.
Then "kubectl logs deploy/synergy-deployment -c sidecar" must show the log lines.
EOF
}

setup_q02() {
  need_cni
  kubectl delete deploy synergy-deployment --ignore-not-found >/dev/null
  kubectl apply -f - >/dev/null <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: synergy-deployment
  namespace: default
spec:
  replicas: 1
  selector:
    matchLabels: {app: synergy}
  template:
    metadata:
      labels: {app: synergy}
    spec:
      containers:
      - name: synergy
        image: busybox:stable
        command:
        - /bin/sh
        - -c
        - |
          i=0
          while true; do
            echo "$(date) synergy log line $i" >> /var/log/synergy-deployment.log
            i=$((i+1)); sleep 5
          done
EOF
  wait_deploy default synergy-deployment
}

check_q02() {
  jqk "Deployment has a container (or native sidecar initContainer) named sidecar" \
    '[(.spec.template.spec.containers // [])[], (.spec.template.spec.initContainers // [])[]] | map(.name) | index("sidecar") != null' \
    deploy synergy-deployment
  jqk "sidecar uses busybox:stable" \
    '[(.spec.template.spec.containers // [])[], (.spec.template.spec.initContainers // [])[]] | map(select(.name=="sidecar"))[0].image == "busybox:stable"' \
    deploy synergy-deployment
  jqk "synergy container mounts a volume at /var/log" \
    '.spec.template.spec.containers[] | select(.name=="synergy") | .volumeMounts // [] | map(.mountPath) | index("/var/log") != null' \
    deploy synergy-deployment
  expect "rollout is complete" kubectl rollout status deploy/synergy-deployment --timeout=60s
  expect_sh "sidecar logs show the application's log lines" \
    "kubectl logs deploy/synergy-deployment -c sidecar --tail=20 | grep -q 'synergy log line'"
}

reset_q02() { kubectl delete deploy synergy-deployment --ignore-not-found >/dev/null; }
