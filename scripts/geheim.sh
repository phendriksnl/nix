#!/usr/bin/env bash
# Zet een willekeurig geheim in geheimen/homelab.yaml, alleen als het nog niet bestaat (idempotent).
# Gebruik: scripts/geheim.sh <a/b/c> [bytes=32]   → ["a"]["b"]["c"] = base64url van <bytes> willekeurige bytes.
# De waarde gaat via stdin naar sops: nooit in argv of in een bestand buiten sops.
set -euo pipefail
cd "$(dirname "$0")/.."
bestand=geheimen/homelab.yaml
pad=${1:?gebruik: $0 <a/b/c> [bytes]}
bytes=${2:-32}
sleutel=$(awk -F/ '{for (i = 1; i <= NF; i++) printf "[\"%s\"]", $i}' <<<"$pad")
sops() { nix run --quiet nixpkgs#sops -- "$@" 2> >(grep -v -e auto-optimise -e '^$' >&2); }

if sops -d --extract "$sleutel" "$bestand" >/dev/null 2>&1; then
  echo "bestaat al: $pad"
  exit 0
fi
openssl rand -base64 "$bytes" | tr '+/' '-_' | tr -d '=\n' | jq -Rs . | sops set --value-stdin "$bestand" "$sleutel"
echo "aangemaakt: $pad"
