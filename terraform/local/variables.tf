variable "kubeconfig_path" {
  description = "Path to the kubeconfig Terraform should use"
  type        = string
  default     = "~/.kube/config"
}

variable "kube_context" {
  description = "Kubeconfig context of the lab cluster (never point this at prod)"
  type        = string
  default     = "kind-lab"
}
