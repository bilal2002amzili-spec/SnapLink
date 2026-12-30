#!/usr/bin/env bash
# Crée ou met à jour le socle permanent. Lancé par "make bootstrap".
# Le stockage de l'état n'existe pas au premier lancement : Terraform démarre
# avec un état local, puis le transfère dans Azure.
set -euo pipefail
cd "$(dirname "$0")/terraform/bootstrap"

override=backend_override.tf # ignoré par Git
if [ ! -f "$override" ] && [ "$(az group exists -n snaplink-bootstrap)" = false ]; then
  printf 'terraform {\n  backend "local" {}\n}\n' > "$override"
fi

if [ -f "$override" ]; then
  terraform init -input=false -reconfigure
  terraform apply -input=false ${AUTO:+-auto-approve}

  # Tant que le transfert n'a pas réussi, on garde de quoi reprendre au prochain lancement.
  mv "$override" "$override.wait"
  trap '[ ! -f "$override.wait" ] || mv "$override.wait" "$override"' EXIT
  # Les droits sur le stockage mettent parfois quelques minutes à être actifs.
  for i in $(seq 20); do
    if terraform init -input=false -migrate-state -force-copy "$@"; then
      rm "$override.wait"
      exit 0
    fi
    echo "Droits pas encore actifs, nouvel essai dans 15 s ($i/20)"
    sleep 15
  done
  exit 1
fi

terraform init -input=false -reconfigure "$@"
terraform apply -input=false ${AUTO:+-auto-approve}
