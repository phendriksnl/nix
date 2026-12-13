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
            "oidc.scopes" = "openid email profile groups";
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
              eth0 = { name = "eth0"; network = "incusbr0"; type = "nic"; };
              root = { path = "/"; pool = "default"; type = "disk"; };
            };
          }];
        };
      };
      networking.firewall.trustedInterfaces = [ "incusbr0" ];
    })
  ];
}
