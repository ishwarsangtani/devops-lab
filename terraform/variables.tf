variable "kubeconfig" {
  description = "Path to the kubeconfig file"
  type        = string
  default     = "~/.kube/config"
}

variable "kube_context" {
  description = "kubeconfig context of the kind cluster"
  type        = string
  default     = "kind-devops-lab"
}

variable "install_argocd" {
  description = "Install Argo CD for the GitOps lab"
  type        = bool
  default     = true
}

variable "chart_versions" {
  description = "Pinned Helm chart versions (bump these to practise upgrades)"
  type        = map(string)
  default = {
    kube_prometheus_stack = "96.3.0"
    opentelemetry         = "0.185.0"
    argo_cd               = "10.20.12"
  }
}

variable "jaeger_image" {
  type    = string
  default = "jaegertracing/jaeger:2.23.0"
}
