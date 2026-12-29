# Platform-level guardrails managed as code: a namespace with default quotas and
# limits, so any workload the platform team onboards inherits sane boundaries.
resource "kubernetes_namespace_v1" "platform" {
  metadata {
    name = "lab-infra"
    labels = {
      "platform.example.com/managed-by" = "terraform"
    }
  }
}

resource "kubernetes_resource_quota_v1" "lab_infra" {
  metadata {
    name      = "lab-budget"
    namespace = kubernetes_namespace_v1.platform.metadata[0].name
  }
  spec {
    hard = {
      "requests.cpu"    = "2"
      "requests.memory" = "4Gi"
      "pods"            = "20"
      "services"        = "10"
    }
  }
}

resource "kubernetes_limit_range_v1" "lab_infra" {
  metadata {
    name      = "lab-defaults"
    namespace = kubernetes_namespace_v1.platform.metadata[0].name
  }
  spec {
    limit {
      type = "Container"
      default = {
        cpu    = "200m"
        memory = "256Mi"
      }
      default_request = {
        cpu    = "50m"
        memory = "64Mi"
      }
    }
  }
}
