# De all-in-one homelab-VM. Alleen hier staan machine-specifieke waarden (VMID, IP).
# VMID 150, bridge vmbr0, 250 GB schijf; aanmaken + installeren met scripts/maak-vm.sh.
{ ... }:
{
  imports = [ ./hardware.nix ./netwerk.nix ];

  networking.hostName = "homelab";

  homelab.enable = true;
  homelab.domein = "lab.barfu.nl";

  sops = {
    defaultSopsFile = ../../../geheimen/homelab.yaml;
    # Ontsleutelen met de ssh-host-sleutel van de VM (zie .sops.yaml).
    age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
  };

  system.stateVersion = "26.05";
}
