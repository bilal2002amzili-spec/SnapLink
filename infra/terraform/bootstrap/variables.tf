variable "location" {
  description = "Région Azure, parmi celles autorisées par l'abonnement"
  type        = string
  default     = "spaincentral"
}

variable "environments" {
  description = "Environnements GitHub"
  type        = set(string)
  default     = ["dev", "recette", "prod"]
}

variable "github_subject_prefix" {
  description = "Début du sujet OIDC. Les dépôts créés depuis juillet 2026 y incluent les identifiants numériques du propriétaire et du dépôt."
  type        = string
  default     = "repo:bilal2002amzili-spec@242643496/SnapLink@1518608580"
}
