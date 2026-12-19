# shellcheck shell=bash
TITLE="Helm: install Argo CD"

task_q01() { cat <<EOF
Install Argo CD in the cluster with Helm:
 1. Add the official Argo CD Helm repository with the name argocd
    (https://argoproj.github.io/argo-helm).
 2. The Argo CD CRDs are already installed in the cluster.
 3. Generate a template of the Argo CD Helm chart (argo-cd) version ${ARGOCD_CHART_VERSION}
    for the argocd namespace and save it to /root/argo-helm.yaml.
    Configure the chart so it does NOT install CRDs.
 4. Install Argo CD with Helm, release name argocd, same version and
    configuration as the template, into the argocd namespace.
EOF
}

setup_q01() {
  need_cni
  ensure_ns argocd
  helm repo remove argocd >/dev/null 2>&1 || true
  helm -n argocd uninstall argocd >/dev/null 2>&1 || true
  rm -f /root/argo-helm.yaml
  if ! kubectl get crd applications.argoproj.io >/dev/null 2>&1; then
    info "Pre-installing the Argo CD CRDs (as in the exam)"
    helm template crds argo-cd --repo https://argoproj.github.io/argo-helm --version "$ARGOCD_CHART_VERSION" \
        --set crds.install=true \
      | awk 'BEGIN{RS="\n---\n"} /\nkind: CustomResourceDefinition\n/{print "---"; print}' \
      | kubectl apply --server-side -f - >/dev/null
  fi
}

check_q01() {
  expect_sh "helm repo 'argocd' points to argoproj.github.io/argo-helm" \
    "helm repo list -o json | jq -e '.[] | select(.name==\"argocd\" and (.url|test(\"argoproj.github.io/argo-helm\")))'"
  expect "/root/argo-helm.yaml exists" test -s /root/argo-helm.yaml
  expect "template is chart version $ARGOCD_CHART_VERSION" grep -q "helm.sh/chart: argo-cd-$ARGOCD_CHART_VERSION" /root/argo-helm.yaml
  expect "template targets namespace argocd" grep -q "namespace: argocd" /root/argo-helm.yaml
  expect_sh "template contains no CRDs" "! grep -q 'kind: CustomResourceDefinition' /root/argo-helm.yaml"
  expect_sh "helm release argocd is deployed in argocd" \
    "helm -n argocd list -o json | jq -e '.[] | select(.name==\"argocd\" and .status==\"deployed\" and .chart==\"argo-cd-$ARGOCD_CHART_VERSION\")'"
  jqk "argocd-server deployment is available" '.status.availableReplicas >= 1' -n argocd deploy argocd-server
}

reset_q01() {
  helm -n argocd uninstall argocd >/dev/null 2>&1 || true
  kubectl delete ns argocd --ignore-not-found --wait=false >/dev/null
  helm repo remove argocd >/dev/null 2>&1 || true
  rm -f /root/argo-helm.yaml
}
