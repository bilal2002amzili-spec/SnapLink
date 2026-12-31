#!/usr/bin/env bash
# Vérifie de l'extérieur que l'application rend son service.
# Usage : deploy/smoke-test.sh <url> <version attendue>
set -euo pipefail
url=$1 version=$2
get() { curl -sS --max-time 5 "$@"; }
fail() { echo "Test de fumée en échec : $1" >&2; exit 1; }

# Les anciens pods peuvent encore répondre quelques secondes.
for i in {1..10}; do
  live=$(get -f "$url/health/live" | jq -r .version) || live=
  [ "$live" = "$version" ] && break
  [ "$i" -lt 10 ] || fail "version « $live » au lieu de « $version »"
  sleep 3
done

get -f -o /dev/null "$url/health/ready" || fail "base de données injoignable"

target="$url/health/live?test-de-fumee"
code=$(get -f "$url/links" --json "{\"url\": \"$target\"}" | jq -r .code) || fail "création d'un lien"
redirect=$(get -o /dev/null -w '%{http_code} %{redirect_url}' "$url/$code")
[ "$redirect" = "302 $target" ] || fail "redirection : $redirect"
[ "$(get -f "$url/links/$code/stats" | jq .clicks)" = 1 ] || fail "compteur de clics"

[ "$(get -o /dev/null -w '%{redirect_url}' "${url/https:/http:}/")" = "$url/" ] || fail "HTTP non redirigé vers HTTPS"
echo "Test de fumée réussi : $url (${version:0:7})"
