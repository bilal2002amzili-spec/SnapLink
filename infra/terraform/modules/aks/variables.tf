variable "name" {
  type = string
}

variable "resource_group" {
  type = object({ id = string, name = string })
}

variable "location" {
  type = string
}

variable "kubernetes_version" {
  type = string
}

variable "node_size" {
  type = string
}

variable "subnet_id" {
  type = string
}

variable "ip_resource_group" {
  description = "Identifiant du groupe qui contient l'adresse publique fixe"
  type        = string
}

variable "tenant_id" {
  type = string
}

variable "admin_object_id" {
  description = "Compte Entra ID administrateur du cluster"
  type        = string
}

variable "deployer_ids" {
  description = "Identités GitHub Actions, par environnement"
  type        = map(string)
}
