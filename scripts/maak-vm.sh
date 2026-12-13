#!/usr/bin/env bash
# Maakt de homelab-VM op Proxmox uit het VMA-image van deze flake.
# Gebruik:  scripts/maak-vm.sh <vmid> <proxmox-host> <storage> [schijfgrootte]
#   bv.     scripts/maak-vm.sh 150 root@slachtedyk storage 250G
# Vereist: ssh als root naar de Proxmox-host; de VMID moet vrij zijn.
set -euo pipefail

vmid=${1:?vmid}
pve=${2:?proxmox-host (bv. root@slachtedyk)}
storage=${3:?storage (bv. storage)}
grootte=${4:-250G}

cd "$(dirname "$0")/.."
image=$(nix build --no-link --print-out-paths .#homelab-image)
vma=$(find "$image" -name '*.vma.zst' | head -n1)
[ -n "$vma" ] || { echo "geen .vma.zst in $image" >&2; exit 1; }

# shellcheck disable=SC2029 # vmid hoort client-side ingevuld te worden
if ssh "$pve" qm status "$vmid" >/dev/null 2>&1; then
  echo "VMID $vmid bestaat al op $pve, stop." >&2
  exit 1
fi

doel="/var/lib/vz/dump/vzdump-qemu-$vmid-homelab.vma.zst"
scp "$vma" "$pve:$doel"
# Argumenten: doel vmid storage grootte (uitgevoerd op de Proxmox-host)
ssh "$pve" bash -s -- "$doel" "$vmid" "$storage" "$grootte" <<'OP'
set -euo pipefail
doel=$1 vmid=$2 storage=$3 grootte=$4
qmrestore "$doel" "$vmid" --storage "$storage" --unique 1
qm set "$vmid" --name homelab --cores 6 --cpu host --memory 24576 --agent enabled=1 --onboot 1
qm resize "$vmid" virtio0 "$grootte"
rm -f "$doel"
qm start "$vmid"
OP
echo "VM $vmid gestart. Volgende stap: host-sleutel in .sops.yaml (zie docs/UITROL.md)."
