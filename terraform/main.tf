# Platform layer for the kind cluster:
#   observability: OpenTelemetry Collector + Jaeger
#   monitoring:    Prometheus + Grafana + Alertmanager (kube-prometheus-stack)
#   argocd:        Argo CD for GitOps
# The app itself is deployed separately with Helm (make deploy) or Argo CD.

resource "kubernetes_namespace_v1" "ns" {
  for_each = toset(["observability", "monitoring", "argocd", "demo"])
  metadata {
    name = each.key
  }
}

# ---------- Jaeger (trace storage + UI, in-memory: fine for a lab) ----------
resource "kubernetes_deployment_v1" "jaeger" {
  metadata {
    name      = "jaeger"
    namespace = kubernetes_namespace_v1.ns["observability"].metadata[0].name
    labels    = { app = "jaeger" }
  }
  spec {
    replicas = 1
    selector {
      match_labels = { app = "jaeger" }
    }
    template {
      metadata {
        labels = { app = "jaeger" }
      }
      spec {
        container {
          name  = "jaeger"
          image = var.jaeger_image
          port {
            name           = "otlp-grpc"
            container_port = 4317
          }
          port {
            name           = "ui"
            container_port = 16686
          }
          resources {
            requests = { cpu = "50m", memory = "128Mi" }
            limits   = { memory = "512Mi" }
          }
        }
      }
    }
  }
}

resource "kubernetes_service_v1" "jaeger" {
  metadata {
    name      = "jaeger"
    namespace = kubernetes_namespace_v1.ns["observability"].metadata[0].name
  }
  spec {
    type     = "NodePort"
    selector = { app = "jaeger" }
    port {
      name        = "otlp-grpc"
      port        = 4317
      target_port = 4317
    }
    port {
      name        = "ui"
      port        = 16686
      target_port = 16686
      node_port   = 31686
    }
  }
}

# ---------- OpenTelemetry Collector ----------
resource "helm_release" "otel_collector" {
  name       = "otel-collector"
  namespace  = kubernetes_namespace_v1.ns["observability"].metadata[0].name
  repository = "https://open-telemetry.github.io/opentelemetry-helm-charts"
  chart      = "opentelemetry-collector"
  version    = var.chart_versions.opentelemetry
  values     = [file("${path.module}/values/otel-collector.yaml")]
  depends_on = [kubernetes_service_v1.jaeger]
}

# ---------- Prometheus + Grafana + Alertmanager ----------
resource "helm_release" "kube_prometheus_stack" {
  name       = "kps"
  namespace  = kubernetes_namespace_v1.ns["monitoring"].metadata[0].name
  repository = "https://prometheus-community.github.io/helm-charts"
  chart      = "kube-prometheus-stack"
  version    = var.chart_versions.kube_prometheus_stack
  values     = [file("${path.module}/values/kube-prometheus-stack.yaml")]
  timeout    = 600
}

# ---------- Argo CD ----------
resource "helm_release" "argocd" {
  count      = var.install_argocd ? 1 : 0
  name       = "argocd"
  namespace  = kubernetes_namespace_v1.ns["argocd"].metadata[0].name
  repository = "https://argoproj.github.io/argo-helm"
  chart      = "argo-cd"
  version    = var.chart_versions.argo_cd
  values     = [file("${path.module}/values/argocd.yaml")]
  timeout    = 600
}
