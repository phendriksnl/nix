# Proxmox-VM (q35/seabios, virtio-schijf). Installatie: nixos-anywhere vanaf de installatie-ISO
# (zie scripts/maak-vm.sh); de schijfindeling staat in schijf.nix (disko).
{ modulesPath, ... }:
{
  imports = [
    (modulesPath + "/profiles/qemu-guest.nix")
    ./schijf.nix
  ];

  boot.loader.grub.enable = true; # apparaat zet disko (EF02-partitie)
  boot.growPartition = true;
  fileSystems."/".autoResize = true;
  services.qemuGuest.enable = true;
}
