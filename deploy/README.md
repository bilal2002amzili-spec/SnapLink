# Déploiement sur Kubernetes

| Dossier | Contenu |
|---|---|
| `cluster/` | Namespaces et droits du compte de déploiement, appliqués une fois par l'administrateur |
| `helm/snaplink/` | Chart de l'application et de PostgreSQL, avec un fichier `values-<env>.yaml` par environnement |

## Déploiement continu

| Événement | Effet |
|---|---|
| Fusion dans `develop` | Déploiement automatique en dev |
| Fusion dans `main` | Déploiement automatique en recette, puis en prod **après validation** |

La prod reçoit l'image testée en recette, désignée par son empreinte `sha256`. Après chaque déploiement, `smoke-test.sh` crée un lien, le suit et vérifie le compteur, en HTTPS. Un échec remet la version précédente en service.

### Réglages GitHub (une seule fois)

1. `make github` affiche les variables à créer. Ce sont des identifiants, pas des secrets.
2. **Settings → Environments** : créer `dev` (branche `develop` seulement), `recette` et `prod` (branche `main` seulement), avec *Required reviewers* pour `prod`.
3. Ajouter `AZURE_CLIENT_ID` dans chaque environnement, et les trois autres variables dans **Settings → Secrets and variables → Actions → Variables**.

Tant que `BASE_DOMAIN` n'existe pas, la CI n'essaie pas de déployer. La supprimer évite des échecs quand le cluster est détruit.

### Rollback

**Actions → Rollback → Run workflow** : choisir la branche (`develop` pour dev, `main` sinon), l'environnement et le SHA à restaurer. Helm garde les 10 dernières révisions ; un SHA inconnu affiche la liste des versions disponibles.

## Essai sur Minikube (PowerShell)

Prérequis : Docker Desktop, `kubectl`, Helm et Minikube. Commandes à lancer depuis la racine du dépôt.

```powershell
# Calico applique les NetworkPolicies, contrairement au réseau par défaut de Minikube
minikube start --cni=calico --cpus=4 --memory=3072 --addons=metrics-server

helm upgrade --install traefik traefik --repo https://traefik.github.io/charts --version 43.4.0 `
  -n traefik --create-namespace --set service.spec.type=ClusterIP

docker build -t snaplink:v1 app
minikube image load snaplink:v1
```

Préparer puis déployer un environnement (`dev`, `recette` ou `prod`) :

```powershell
$envName = "dev"
kubectl apply -f deploy/cluster/namespaces.yaml
kubectl apply -n $envName -f deploy/cluster/deployer-rbac.yaml

# Mot de passe aléatoire, créé une seule fois et jamais écrit dans un fichier
kubectl create secret generic snaplink-secrets -n $envName `
  --from-literal=postgres-password=$([guid]::NewGuid().ToString("N"))

helm upgrade --install snaplink deploy/helm/snaplink -n $envName `
  -f "deploy/helm/snaplink/values-$envName.yaml" `
  --set image.repository=snaplink --set image.tag=v1 `
  --set ingress.clusterIssuer="" --wait
```

Accéder à l'application : ajouter `127.0.0.1 dev.snaplink.local` au fichier `hosts`, puis lancer `kubectl port-forward -n traefik svc/traefik 80:80`.

## Retour arrière

```powershell
helm history snaplink -n prod
helm rollback snaplink <révision> -n prod --wait
```

Le rollback restaure l'application, **pas le schéma de la base**. Une migration doit donc rester compatible avec la version précédente : ajouter une colonne d'abord, supprimer l'ancienne dans une version suivante.

## À savoir

- Let's Encrypt limite à 5 le nombre de certificats identiques par semaine : ne pas dépasser 5 `make rebuild` par semaine.
- Le mot de passe PostgreSQL n'est lu qu'à la création de la base : modifier le Secret ensuite ne le change pas.
- `helm uninstall` conserve le volume de données.
- Le HPA affiche `<unknown>` pendant environ deux minutes après un démarrage.
