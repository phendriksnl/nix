# Installatie-ISO voor de homelab-VM: sshd met Patricks sleutel en al het eind-IP, zodat
# nixos-anywhere er direct op kan.
# Bouwen kan zonder KVM: nix build .#installer-iso
{ modulesPath, lib, ... }:
{
  imports = [
    (modulesPath + "/installer/cd-dvd/installation-cd-minimal.nix")
    ./machines/homelab/netwerk.nix
  ];

  services.openssh.enable = true;
  services.openssh.settings.PasswordAuthentication = lib.mkForce false;
  users.users.root.openssh.authorizedKeys.keys = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICBlphUAPpNaRKO2MRY1FVyUX1s8ADsFoe+OdIL1nuwo deck"
  ];
  # Proxmox-console
  boot.kernelParams = [ "console=ttyS0,115200" "console=tty0" ];
  services.qemuGuest.enable = true;
  nix.settings.experimental-features = [ "nix-command" "flakes" ];
  image.baseName = lib.mkForce "nixos-installer-patrick";
  # Geen ZFS nodig voor de homelab-schijf (ext4).
  boot.supportedFilesystems.zfs = lib.mkForce false;
}
