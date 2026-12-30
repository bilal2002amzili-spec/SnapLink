# Règles de contribution

## Branches

```text
feature/*  --PR-->  develop  --PR-->  main
                    (dev)             (recette, puis prod après validation)
```

| Branche | Rôle | Environnement |
|---|---|---|
| `feature/<sujet>` | Un changement, créé depuis `develop` | Aucun |
| `develop` | Intégration | `dev` |
| `main` | Version livrable | `recette`, puis `prod` après validation manuelle |

- `main` et `develop` sont protégées : toute modification passe par une pull request.
- Les pull requests sont fusionnées avec un **merge commit**. Un squash de `develop` vers `main` ferait diverger les deux branches.

## Commits

Format [Conventional Commits](https://www.conventionalcommits.org/fr/) : `type: description au présent`

| Type | Usage |
|---|---|
| `feat` | Nouvelle capacité |
| `fix` | Correction |
| `test` | Tests |
| `docs` | Documentation |
| `ci` | Pipeline |
| `refactor` | Réécriture sans changement de comportement |
| `chore` | Entretien du dépôt |

Exemple : `fix: refuse les URL sans nom de domaine`

## Secrets

Aucun secret dans Git : `.env` en local, secrets GitHub dans le pipeline. Avant un push, analyser les commits depuis la racine du dépôt (PowerShell) :

```powershell
docker run --rm -v "${PWD}:/repo" ghcr.io/gitleaks/gitleaks:v8.30.1 git /repo --redact
```

Si un secret a été poussé, il faut d'abord le **révoquer** : le supprimer du code ne le retire pas de l'historique.
