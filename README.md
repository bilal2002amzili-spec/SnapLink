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

## Lancer en local (PowerShell)

Prérequis : Python 3.14 et une base PostgreSQL. Depuis le dossier `app/` :

```powershell
python -m venv .venv
.venv\Scripts\Activate.ps1
pip install -e ".[dev]"
Copy-Item ..\.env.example ..\.env   # puis renseigner DATABASE_URL
alembic upgrade head
uvicorn snaplink.main:app --no-access-log
```

## Tests

Les tests utilisent une vraie base PostgreSQL, **dédiée aux tests** car elle est vidée à chaque exécution :

```powershell
$env:TEST_DATABASE_URL = "postgresql+psycopg://<utilisateur>:<mot_de_passe>@localhost:5432/snaplink_test"
pytest
```

La commande échoue si la couverture est inférieure à 80 %.
