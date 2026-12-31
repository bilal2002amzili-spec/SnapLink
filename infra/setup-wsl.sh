#!/usr/bin/env bash
# Installe dans Ubuntu (WSL) les outils utilisés par le Makefile :
#   wsl -d Ubuntu-26.04 -u root bash infra/setup-wsl.sh
set -euo pipefail

TERRAFORM=1.17.3
KUBECTL=v1.36.8
HELM=v4.3.3
KUBELOGIN=v0.2.23
ANSIBLE_CORE=2.22.1

cd "$(dirname "$0")"
infra=$PWD
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

export DEBIAN_FRONTEND=noninteractive
rm -f /etc/apt/sources.list.d/azure-cli.list # recréé plus bas, avec sa clé
apt-get update -q
apt-get install -qy --no-install-recommends ca-certificates curl gpg jq make git unzip python3-venv

# Azure CLI, depuis le dépôt signé de Microsoft
curl -fsSL https://packages.microsoft.com/keys/microsoft.asc | gpg --dearmor --yes -o /usr/share/keyrings/microsoft.gpg
echo "deb [arch=amd64 signed-by=/usr/share/keyrings/microsoft.gpg] https://packages.microsoft.com/repos/azure-cli/ $(. /etc/os-release && echo "$VERSION_CODENAME") main" \
  > /etc/apt/sources.list.d/azure-cli.list
apt-get update -q
apt-get install -qy --no-install-recommends azure-cli

# Binaires, vérifiés avec l'empreinte publiée par chaque projet
cd "$tmp"
fetch() { curl -fsSL --retry 3 -o "$2" "$1"; }

tf=terraform_${TERRAFORM}_linux_amd64.zip
fetch "https://releases.hashicorp.com/terraform/$TERRAFORM/$tf" "$tf"
fetch "https://releases.hashicorp.com/terraform/$TERRAFORM/terraform_${TERRAFORM}_SHA256SUMS" tf.sums
grep " $tf\$" tf.sums | sha256sum -c -
unzip -qo "$tf" terraform -d /usr/local/bin

fetch "https://dl.k8s.io/release/$KUBECTL/bin/linux/amd64/kubectl" kubectl
echo "$(curl -fsSL "https://dl.k8s.io/release/$KUBECTL/bin/linux/amd64/kubectl.sha256")  kubectl" | sha256sum -c -
install -m 755 kubectl /usr/local/bin/

helm=helm-$HELM-linux-amd64.tar.gz
fetch "https://get.helm.sh/$helm" "$helm"
curl -fsSL "https://get.helm.sh/$helm.sha256sum" | sha256sum -c -
tar xzf "$helm" && install -m 755 linux-amd64/helm /usr/local/bin/

fetch "https://github.com/Azure/kubelogin/releases/download/$KUBELOGIN/kubelogin-linux-amd64.zip" kubelogin-linux-amd64.zip
fetch "https://github.com/Azure/kubelogin/releases/download/$KUBELOGIN/kubelogin-linux-amd64.zip.sha256" kl.sum
sha256sum -c kl.sum
unzip -qoj kubelogin-linux-amd64.zip bin/linux_amd64/kubelogin -d /usr/local/bin

# Ansible, isolé du Python du système
python3 -m venv /opt/ansible
/opt/ansible/bin/pip install -q "ansible-core==$ANSIBLE_CORE" kubernetes
for i in 1 2 3; do # Galaxy coupe parfois la connexion
  /opt/ansible/bin/ansible-galaxy collection install -r "$infra/ansible/requirements.yml" -p /usr/share/ansible/collections && break
  [ "$i" -lt 3 ] || exit 1
  sleep 5
done
ln -sf /opt/ansible/bin/ansible-playbook /usr/local/bin/

echo "Outils installés."
