# shellcheck shell=bash
TITLE="CRDs (cert-manager)"

task_q08() { cat <<'EOF'
 1. Verify that cert-manager is deployed in the cluster.
 2. Create a list of all cert-manager CustomResourceDefinitions and save it
    to /root/resources.yaml. Use kubectl's default output format; do not set
    an output format.
 3. Using kubectl, extract the documentation for the subject specification
    field of the Certificate custom resource and save it to /root/subject.yaml.
EOF
}

setup_q08() {
  need_cni
  if ! kubectl get ns cert-manager >/dev/null 2>&1; then
    info "Installing cert-manager $CERT_MANAGER_VERSION"
    kubectl apply -f "https://github.com/cert-manager/cert-manager/releases/download/${CERT_MANAGER_VERSION}/cert-manager.yaml" >/dev/null
  fi
  wait_deploy cert-manager cert-manager
  rm -f /root/resources.yaml /root/subject.yaml
}

check_q08() {
  expect "/root/resources.yaml exists" test -s /root/resources.yaml
  expect_sh "it uses the default table format (not -o yaml/json)" "! grep -qE '^(apiVersion|kind):|^\{' /root/resources.yaml"
  local n
  for n in certificates certificaterequests issuers clusterissuers orders challenges; do
    expect "lists $n.*cert-manager.io" grep -qE "^$n\.(acme\.)?cert-manager\.io" /root/resources.yaml
  done
  expect_sh "lists only cert-manager CRDs" "! grep -v '^NAME' /root/resources.yaml | grep -v '^[[:space:]]*$' | grep -v 'cert-manager.io'"
  expect "/root/subject.yaml exists" test -s /root/subject.yaml
  expect "it documents Certificate spec.subject" grep -qE 'FIELD: +subject' /root/subject.yaml
  expect "it lists the subject fields (e.g. organizations)" grep -q 'organizations' /root/subject.yaml
}

reset_q08() { rm -f /root/resources.yaml /root/subject.yaml; }
