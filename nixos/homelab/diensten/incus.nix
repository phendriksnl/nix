# Incus (incus.<domein>): containers en VM's met web-UI. API alleen op 127.0.0.1:8443 (eigen TLS); Caddy proxyt.
# Login via Authelia-OIDC (publieke client, PKCE); alleen homelab_admins (een OIDC-gebruiker is volledig beheerder).
# Bridge incusbr0 = 10.200.0.1/24 (NAT); opslag: dir-pool op de VM-schijf. /var/lib/incus zit niet in restic
# (VM-schijven; HAOS maakt eigen back-ups).
{ config, lib, ... }:
let
  cfg = config.homelab;
  d = cfg.diensten.incus;
in
{
  config = lib.mkMerge [
    {
      homelab.diensten.incus = {
        enable = lib.mkDefault cfg.standaardDiensten;
        sub = "incus";
        poort = 8443;
        upstreamTls = true;
        auth = "oidc";
        groep = "homelab_admins";
        oidc = { publiek = true; redirectPaden = [ "/oidc/callback" ]; };
        tegel = { titel = "Incus"; icoon = "si:linuxcontainers"; };
      };
    }
    (lib.mkIf (cfg.enable && d.enable) {
      virtualisation.incus = {
        enable = true;
        ui.enable = true;
        preseed = {
          config = {
            "core.https_address" = "127.0.0.1:${toString d.poort}";
            "oidc.issuer" = "https://auth.${cfg.domein}";
            "oidc.client.id" = "incus";
            # Komma-gescheiden; offline_access voor refresh tokens (anders elk uur opnieuw inloggen).
            "oidc.scopes" = "openid,email,profile,groups,offline_access";
            # Alleen JWT-access-tokens die voor Incus bedoeld zijn (Authelia: audience incus, RS256).
            "oidc.audience" = "incus";
          };
          networks = [{
            name = "incusbr0";
            type = "bridge";
            config = { "ipv4.address" = "10.200.0.1/24"; "ipv4.nat" = "true"; "ipv6.address" = "none"; };
          }];
          storage_pools = [{ name = "default"; driver = "dir"; }];
          profiles = [{
            name = "default";
            devices = {
              # Gasten zitten vast aan hun eigen IP en MAC (de host vertrouwt 10.200.0.10 voor NFS/alleenCaddy).
              eth0 = {
                name = "eth0"; network = "incusbr0"; type = "nic";
                "security.ipv4_filtering" = "true"; "security.mac_filtering" = "true";
              };
              root = { path = "/"; pool = "default"; type = "disk"; };
            };
          }];
        };
      };
      # Gasten krijgen van de host alleen DNS en DHCP (dnsmasq van Incus), niet de rest van de VM.
      networking.firewall.interfaces.incusbr0 = { allowedUDPPorts = [ 53 67 ]; allowedTCPPorts = [ 53 ]; };
      # Geen nieuwe verbindingen de bridge in via forward (bv. Forgejo-runner-jobs in podman); Caddy gaat via output
      # en lokale processen worden per gast in homelab-lo (alleenCaddy) tegengehouden.
      networking.nftables.tables.homelab-incus = {
        family = "inet";
        content = ''
          chain forward {
            type filter hook forward priority 0; policy accept;
            oifname "incusbr0" ct state new drop
          }
        '';
      };
    })
  ];
}
