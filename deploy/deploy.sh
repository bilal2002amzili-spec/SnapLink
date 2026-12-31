#!/usr/bin/env bash
# Déploie une version, la teste, et revient à la précédente en cas d'échec.
# Usage : deploy/deploy.sh <environnement> <sha> <hôte> [empreinte de l'image]
set -euo pipefail
env=$1 version=$2 host=$3 digest=${4:-}
cd "$(dirname "$0")"

# Dernière version en service, à restaurer si le test de fumée échoue.
previous=
releases=$(helm list -n "$env" --filter '^snaplink$' -o json | jq length)
if [ "$releases" -gt 0 ]; then
  previous=$(helm history snaplink -n "$env" -o json | jq -r '[.[] | select(.status == "deployed") | .revision] | last // empty')
fi

# Helm attend que les pods soient prêts, et annule lui-même si ce n'est pas le cas.
helm upgrade --install snaplink helm/snaplink -n "$env" -f "helm/snaplink/values-$env.yaml" \
  --set-string "image.tag=$version" --set-string "image.digest=$digest" --set-string "host=$host" \
  --description "$version" --rollback-on-failure --wait --timeout 5m

# Le premier certificat demande une à deux minutes ; ensuite il est déjà prêt.
if kubectl wait -n "$env" certificate/snaplink-tls --for=create --timeout=30s &&
  kubectl wait -n "$env" certificate/snaplink-tls --for=condition=Ready --timeout=5m &&
  ./smoke-test.sh "https://$host" "$version"; then
  echo "$env : version ${version:0:7} en service sur https://$host"
  exit 0
fi

if [ -z "$previous" ]; then
  echo "Échec du premier déploiement : aucune version précédente à restaurer." >&2
else
  echo "Échec du test de fumée : retour à la révision $previous." >&2
  helm rollback snaplink "$previous" -n "$env" --wait --timeout 4m
fi
exit 1
