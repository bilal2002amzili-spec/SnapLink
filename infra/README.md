# Infrastructure Azure

| Dossier | Contenu |
|---|---|
| `terraform/bootstrap` | Socle permanent : état Terraform, adresse IP fixe, identités GitHub Actions |
| `terraform/infra` | Partie jetable : groupe de ressources, réseau et cluster AKS |
| `terraform/modules` | Modules `network` et `aks` |
| `ansible` | Configuration du cluster : namespaces, quotas, droits, réseau, secrets, Traefik, cert-manager |

## Préparation (une seule fois)

Dans PowerShell, à la racine du dépôt :

```powershell
wsl --install Ubuntu-26.04
wsl -d Ubuntu-26.04 -u root bash infra/setup-wsl.sh
```

Puis dans Ubuntu :

```bash
az login --use-device-code
make bootstrap
make github   # variables à créer dans GitHub
```

## Commandes

| Commande | Effet |
|---|---|
| `make plan` | Montre ce qui changerait, sans rien modifier |
| `make up` | Crée le cluster, le configure, déploie l'application et installe la supervision |
| `make grafana` | Ouvre Grafana sur le poste |
| `make stop` / `make start` | Arrête ou redémarre le cluster, sans perdre les données |
| `make down` | Détruit le cluster **et les données PostgreSQL**, garde le socle |
| `make rebuild` | `down` puis `up`, **sans demander confirmation** |

`make up` déploie l'image du dernier commit de `main`. Pour en choisir une autre : `make up IMAGE_TAG=<sha>`. L'image doit être publiée sur GHCR et publique.

## Secrets

Ansible génère un mot de passe PostgreSQL par environnement dans `~/.config/snaplink`, hors du dépôt, et le réutilise ensuite. Supprimer ce dossier alors que les bases existent couperait l'application de ses données.

## À savoir

- L'abonnement est limité à 6 vCPU par région, dont 4 pour cette famille de VM : deux nœuds au maximum.
- Une mise à jour de Kubernetes ajoute un nœud temporaire. Elle n'est donc possible que si un seul nœud est actif.
