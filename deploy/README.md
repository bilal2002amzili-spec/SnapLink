# Déploiement sur Kubernetes

| Dossier | Contenu |
|---|---|
| `cluster/` | Namespaces et droits du compte de déploiement, appliqués une fois par l'administrateur |
| `helm/snaplink/` | Chart de l'application et de PostgreSQL, avec un fichier `values-<env>.yaml` par environnement |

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
  --set image.repository=snaplink --set image.tag=v1 --wait
```

Accéder à l'application : ajouter `127.0.0.1 dev.snaplink.local` au fichier `hosts`, puis lancer `kubectl port-forward -n traefik svc/traefik 80:80`.

## Retour arrière

```powershell
helm history snaplink -n prod
helm rollback snaplink <révision> -n prod --wait
```

Le rollback restaure l'application, **pas le schéma de la base**. Une migration doit donc rester compatible avec la version précédente : ajouter une colonne d'abord, supprimer l'ancienne dans une version suivante.

## À savoir

- Le mot de passe PostgreSQL n'est lu qu'à la création de la base : modifier le Secret ensuite ne le change pas.
- `helm uninstall` conserve le volume de données.
- Le HPA affiche `<unknown>` pendant environ deux minutes après un démarrage.
