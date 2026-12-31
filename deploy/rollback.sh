#!/usr/bin/env bash
# Remet en service une version déjà déployée.
# Usage : deploy/rollback.sh <environnement> <sha> <hôte>
set -euo pipefail
env=$1 wanted=$2 host=$3
cd "$(dirname "$0")"
[[ $wanted =~ ^[0-9a-f]{7,40}$ ]] || { echo "SHA invalide : 7 à 40 caractères hexadécimaux." >&2; exit 1; }

# deploy.sh enregistre le SHA complet comme description de chaque révision.
history=$(helm history snaplink -n "$env" -o json)
read -r revision version < <(jq -r --arg v "$wanted" \
  '[.[] | select(.description | startswith($v))] | last // empty | "\(.revision) \(.description)"' <<< "$history") || {
  echo "Version $wanted absente de l'historique de $env. Versions disponibles :" >&2
  jq -r '.[] | select(.description | test("^[0-9a-f]{40}$")) | "  \(.description[0:7])  \(.updated)"' <<< "$history" >&2
  exit 1
}

helm rollback snaplink "$revision" -n "$env" --wait --timeout 4m
./smoke-test.sh "https://$host" "$version"
echo "$env : version ${version:0:7} restaurée en $SECONDS s"
