# De all-in-one homelab-VM. Alleen hier staan machine-specifieke waarden (IP in netwerk.nix).
# Bridge vmbr0, 250 GB schijf; aanmaken + installeren met scripts/maak-vm.sh.
{ config, lib, ... }:
{
  imports = [ ./hardware.nix ./netwerk.nix ];

  networking.hostName = "homelab";

  homelab.enable = true;
  homelab.domein = "lab.barfu.nl";
  # Keuze Patrick (2026-12-13): inloggen met alleen wachtwoord, geen TOTP/WebAuthn.
  homelab.auth.beleid = "one_factor";
  # Forgejo-SSH op LAN: kloon-URL met het VM-adres (git.<domein> wijst naar de publieke gateway).
  services.forgejo.settings.server.SSH_DOMAIN =
    builtins.head (lib.splitString "/" (builtins.head config.systemd.network.networks."10-lan".address));

  # Verzamelsite (lab.barfu.nl / dashboard.lab.barfu.nl): projecten en links naar buiten deze machine.
  homelab.overzicht = {
    projecten = [ "phendriksnl/nix" ];
    links = [
      { titel = "GitHub"; url = "https://github.com/phendriksnl"; groep = "Projecten"; }
      { titel = "phendriksnl/nix"; url = "https://github.com/phendriksnl/nix"; groep = "Projecten"; }
      { titel = "hendriks.pm"; url = "https://hendriks.pm"; groep = "Sites"; }
      { titel = "barfu-dashboard"; url = "https://dashboard.barfu.nl"; groep = "Sites"; }
    ];
  };

  sops = {
    defaultSopsFile = ../../../geheimen/homelab.yaml;
    # Ontsleutelen met de ssh-host-sleutel van de VM (zie .sops.yaml).
    age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
  };

  system.stateVersion = "26.05";
}
