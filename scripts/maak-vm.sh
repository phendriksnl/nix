#!/usr/bin/env bash
# Maakt de homelab-VM op Proxmox en installeert hem met nixos-anywhere. Geen KVM nodig op deze machine.
# Gebruik:  scripts/maak-vm.sh [<vmid> <proxmox-host> <storage> [schijf-GB]]
#   bv.     scripts/maak-vm.sh 100 root@<proxmox-host> local-lvm 250
# Zonder argumenten komen de waarden uit MAAK_VM_VMID, MAAK_VM_PVE, MAAK_VM_STORAGE en MAAK_VM_GB, uit de
# omgeving of uit het lokale, niet-getrackte ${XDG_CONFIG_HOME:-$HOME/.config}/nix/deploy.env
# (voorbeeld: deploy.env.example). Argumenten gaan voor.
# Vereist: ssh als root naar de Proxmox-host; de VMID moet vrij zijn.
# Het IP van VM en installer staat in nixos/machines/homelab/netwerk.nix.
set -euo pipefail

conf="${XDG_CONFIG_HOME:-$HOME/.config}/nix/deploy.env"
# shellcheck source=/dev/null
[ -f "$conf" ] && . "$conf"
fout() { echo "maak-vm.sh: $1 ontbreekt (argument, omgeving of $conf; zie deploy.env.example)" >&2; exit 1; }

vmid=${1:-${MAAK_VM_VMID:-}};      [ -n "$vmid" ] || fout "vmid (MAAK_VM_VMID)"
pve=${2:-${MAAK_VM_PVE:-}};        [ -n "$pve" ] || fout "proxmox-host (MAAK_VM_PVE)"
storage=${3:-${MAAK_VM_STORAGE:-}}; [ -n "$storage" ] || fout "storage (MAAK_VM_STORAGE)"
gb=${4:-${MAAK_VM_GB:-250}}

cd "$(dirname "$0")/.."
ip=$(nix eval --raw .#nixosConfigurations.homelab.config.systemd.network.networks.10-lan.address --apply 'a: builtins.head (builtins.split "/" (builtins.head a))')
iso=$(find "$(nix build --no-link --print-out-paths .#installer-iso)" -type f -name '*.iso' | head -n1)
isonaam=$(basename "$iso")

# shellcheck disable=SC2029 # vmid hoort client-side ingevuld te worden
if ssh "$pve" qm status "$vmid" >/dev/null 2>&1; then
  echo "VMID $vmid bestaat al op $pve, stop." >&2
  exit 1
fi

scp "$iso" "$pve:/var/lib/vz/template/iso/$isonaam"
ssh "$pve" bash -s -- "$vmid" "$storage" "$gb" "$isonaam" <<'OP'
set -euo pipefail
vmid=$1 storage=$2 gb=$3 iso=$4
qm create "$vmid" --name homelab --machine q35 --ostype l26 \
  --cores 6 --cpu host --memory 24576 --balloon 0 \
  --net0 virtio,bridge=vmbr0 --scsihw virtio-scsi-single \
  --virtio0 "$storage:$gb,discard=on,iothread=1" \
  --ide2 "local:iso/$iso,media=cdrom" --boot 'order=virtio0;ide2' \
  --serial0 socket --agent enabled=1 --onboot 1
qm start "$vmid"
OP

echo "Wachten tot de installer op $ip luistert..."
for _ in $(seq 60); do
  ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=3 "root@$ip" true 2>/dev/null && break
  sleep 5
done

nix run github:nix-community/nixos-anywhere -- --flake .#homelab --target-host "root@$ip"

# shellcheck disable=SC2029
ssh "$pve" qm set "$vmid" --delete ide2
echo "Klaar: VM $vmid draait NixOS op $ip. Volgende stap: docs/UITROL.md (host-sleutel in .sops.yaml)."
