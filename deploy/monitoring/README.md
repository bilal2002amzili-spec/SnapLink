# Supervision

| Outil | Rôle |
|---|---|
| Prometheus | Mesure toutes les 15 s, garde 7 jours |
| Blackbox exporter | Visite chaque environnement en HTTPS, comme un utilisateur |
| Alertmanager | Envoie les alertes sur Slack |
| Loki et Alloy | Stockent (3 jours) et collectent les logs |
| Grafana | Affiche `dashboard.json` |

`make monitoring` installe tout. `make up` et `make rebuild` l'appellent après le déploiement de l'application.

## Notifications Slack

Créer un *Incoming Webhook* sur <https://api.slack.com/apps>, puis dans Ubuntu :

```bash
mkdir -p ~/.config/snaplink
read -rs url && (umask 077; echo "$url" > ~/.config/snaplink/slack-webhook) # coller l'adresse, puis Entrée
make monitoring
```

Cette adresse est un secret : elle reste hors du dépôt. Sans elle, les alertes ne sont visibles que dans Grafana.

## Grafana

`make grafana`, puis <http://localhost:3000>. Grafana n'a aucune adresse publique et demande un mot de passe, généré dans `~/.config/snaplink/grafana-admin`.

## Alertes

| Alerte | Condition, pendant 1 minute |
|---|---|
| `ApplicationIndisponible` | La sonde HTTPS échoue |
| `TauxErreursEleve` | Plus de 5 % de réponses 5xx |
| `LatenceElevee` | Latence p95 au-dessus de 300 ms |

Les deux dernières attendent un trafic d'au moins une requête toutes les 10 s : sur quelques visites, un pourcentage n'a pas de sens.

Pour provoquer une vraie panne, mesurer le délai puis réparer automatiquement :

```bash
export KUBECONFIG=infra/.kubeconfig
HOLD=120 deploy/monitoring/test-alerts.sh recette erreurs recette.<domaine>
```

Pannes possibles : `indisponible`, `erreurs`, `latence`. `HOLD` est le temps laissé pour les captures d'écran. Le script refuse la prod.

## À savoir

- Les logs sont perdus si le pod Loki est recréé, et les mesures le sont après `make down`.
- Si le cluster entier s'arrête, l'alerte s'arrête avec lui.
