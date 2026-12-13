# De all-in-one homelab-VM. Alleen hier staan machine-specifieke waarden (VMID, IP).
# VMID 150 op Proxmox-node met bridge vmbr0; schijf wordt na import vergroot naar 250 GB (scripts/maak-vm.sh).
{ ... }:
{
  imports = [ ./hardware.nix ];

  networking = {
    hostName = "homelab";
    useDHCP = false;
    interfaces.ens18.ipv4.addresses = [{ address = "10.10.20.150"; prefixLength = 24; }];
    defaultGateway = "10.10.20.10";
    nameservers = [ "10.10.20.10" ];
  };

  sops = {
    defaultSopsFile = ../../../geheimen/homelab.yaml;
    # Ontsleutelen met de ssh-host-sleutel van de VM (zie .sops.yaml).
    age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
  };

  system.stateVersion = "26.05";
}
