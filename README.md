# SnapLink

Raccourcisseur d'URL avec compteur de clics, support d'un projet DevOps individuel (EMSI).

## Routes

| Route | Rôle |
|---|---|
| `GET /` | Page web |
| `POST /links` | Crée un lien court (URL `http` ou `https` uniquement) |
| `GET /{code}` | Redirige et compte le clic |
| `GET /links/{code}/stats` | Nombre de clics d'un lien |
| `GET /health/live` | Le processus répond |
| `GET /health/ready` | La base de données répond |
| `GET /metrics` | Métriques Prometheus |

## Lancer avec Docker

Prérequis : Docker Desktop. Depuis la racine du dépôt :

```powershell
Copy-Item .env.example .env   # puis remplacer <mot_de_passe>
docker compose up --build --wait
```

L'application répond sur http://localhost:8000. Les migrations sont appliquées avant son démarrage.

`docker compose down` arrête tout en gardant les données (`down -v` les supprime).

## Tests

Prérequis : Python 3.14 et la base Docker démarrée. Les tests utilisent une vraie base PostgreSQL, **dédiée aux tests** car elle est vidée à chaque exécution :

```powershell
docker compose exec db createdb -U snaplink snaplink_test   # une seule fois
cd app
python -m venv .venv
.venv\Scripts\Activate.ps1
pip install -e ".[dev]"
$env:TEST_DATABASE_URL = "postgresql+psycopg://snaplink:<mot_de_passe>@localhost:5432/snaplink_test"
pytest
```

La commande échoue si la couverture est inférieure à 80 %.

## Déployer sur Kubernetes

Chart Helm, environnements et rollback : voir [deploy/README.md](deploy/README.md).

## Créer l'infrastructure Azure

Terraform, Ansible et commandes `make` : voir [infra/README.md](infra/README.md).

## Superviser

Dashboard, alertes et logs : voir [deploy/monitoring/README.md](deploy/monitoring/README.md).

## Contribuer

Branches, commits et gestion des secrets : voir [CONTRIBUTING.md](CONTRIBUTING.md).
