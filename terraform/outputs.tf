output "urls" {
  value = {
    app        = "http://localhost:8000"
    grafana    = "http://localhost:3000  (admin / admin)"
    prometheus = "http://localhost:9090"
    jaeger     = "http://localhost:16686"
    argocd     = var.install_argocd ? "http://localhost:8088  (admin / see: make argocd-password)" : "not installed"
  }
}
