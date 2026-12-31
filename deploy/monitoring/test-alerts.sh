#!/usr/bin/env bash
# Provoque une vraie panne, mesure le délai de l'alerte, puis répare.
# Usage : deploy/monitoring/test-alerts.sh <dev|recette> <indisponible|erreurs|latence> <hôte>
set -euo pipefail
env=$1 fault=$2 url=https://$3
[[ $env =~ ^(dev|recette)$ ]] || { echo "Interdit sur $env : ce script casse l'application." >&2; exit 1; }

sql() { kubectl exec -n "$env" snaplink-db-0 -- psql -qAt -v ON_ERROR_STOP=1 -U snaplink -c "$1"; }
target="$url/health/live?test-alerte"
traffic() { while :; do curl -s -o /dev/null --max-time 10 --json "{\"url\": \"$target\"}" "$url/links" || true; sleep 0.2; done; }

case $fault in
  indisponible)
    alert=ApplicationIndisponible
    break_it() { kubectl scale -n "$env" deploy/snaplink --replicas=0; }
    repair() { kubectl scale -n "$env" deploy/snaplink --replicas=1; }
    ;;
  erreurs) # la table disparaît : créer un lien renvoie une erreur 500
    alert=TauxErreursEleve
    break_it() { sql 'ALTER TABLE links RENAME TO links_panne'; }
    repair() { sql 'ALTER TABLE links_panne RENAME TO links'; }
    ;;
  latence) # chaque création de lien attend 600 ms dans PostgreSQL
    alert=LatenceElevee
    break_it() {
      sql "CREATE FUNCTION panne() RETURNS trigger LANGUAGE plpgsql AS 'BEGIN PERFORM pg_sleep(0.6); RETURN NEW; END'"
      sql 'CREATE TRIGGER panne BEFORE INSERT ON links FOR EACH ROW EXECUTE FUNCTION panne()'
    }
    repair() { sql 'DROP FUNCTION panne CASCADE'; }
    ;;
  *) echo "Panne inconnue : $fault" >&2; exit 1 ;;
esac

active() {
  kubectl get --raw "/api/v1/namespaces/monitoring/services/monitoring-alertmanager:9093/proxy/api/v2/alerts?active=true&filter=alertname=$alert&filter=env=$env" | jq length
}
[ "$(active)" = 0 ] || { echo "$alert est déjà active sur $env." >&2; exit 1; }

cleanup() {
  trap - EXIT
  kill "${pid:-}" 2> /dev/null || true
  repair && [ "$fault" = indisponible ] || sql "DELETE FROM links WHERE url LIKE '%?test-alerte'"
  echo "Panne réparée à $(date +%T)."
}
trap cleanup EXIT
trap 'exit 1' INT TERM

if [ "$fault" != indisponible ]; then traffic & pid=$!; fi
break_it
SECONDS=0
echo "Panne « $fault » provoquée sur $env à $(date +%T)."
until [ "$(active)" -gt 0 ]; do
  [ "$SECONDS" -lt 300 ] || { echo "Aucune alerte après 5 minutes." >&2; exit 1; }
  sleep 2
done
echo "$alert reçue par Alertmanager en $SECONDS s ; la notification part 10 s plus tard."
sleep "${HOLD:-15}" # HOLD=120 laisse le temps de faire les captures d'écran
