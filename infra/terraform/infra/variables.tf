variable "kubernetes_version" {
  type    = string
  default = "1.36"
}

variable "node_size" {
  description = "2 vCPU et 8 Go : la moins chère acceptée pour un pool système avec un quota disponible"
  type        = string
  default     = "Standard_D2as_v4"
}

# --- Fournies par bootstrap (bootstrap.auto.tfvars.json) ---
variable "location" {
  type = string
}

variable "bootstrap_resource_group" {
  type = object({ id = string, name = string })
}

variable "ingress_ip" {
  type = object({ name = string, address = string })
}

variable "github_principal_ids" {
  description = "Identité GitHub de chaque environnement"
  type        = map(string)
}
