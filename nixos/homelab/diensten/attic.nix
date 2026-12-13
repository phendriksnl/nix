# Attic (cache.<domein>): eigen Nix-binary-cache. API met tokens (attic login), dus geen Authelia ervoor.
# Tokens maken: atticd-atticadm make-token (zie docs/UITROL.md). Sleutel: sops attic/rs256 (RSA, base64).
{ config, lib, ... }:
let
  cfg = config.homelab;
  d = cfg.diensten.attic;
in
{
  config = lib.mkMerge [
    {
      homelab.diensten.attic = {
        enable = lib.mkDefault cfg.standaardDiensten;
        sub = "cache";
        poort = 8086;
        auth = "geen";
        paden = [ "/var/lib/private/atticd" ]; # DynamicUser: /var/lib/atticd is een symlink
        tegel = { titel = "Nix-cache"; icoon = "si:nixos"; };
      };
    }
    (lib.mkIf (cfg.enable && d.enable) {
      sops.secrets."attic/rs256" = { };
      sops.templates."atticd.env" = {
        content = "ATTIC_SERVER_TOKEN_RS256_SECRET_BASE64=${config.sops.placeholder."attic/rs256"}\n";
        restartUnits = [ "atticd.service" ];
      };
      services.atticd = {
        enable = true;
        environmentFile = config.sops.templates."atticd.env".path;
        settings = {
          listen = "127.0.0.1:${toString d.poort}";
          api-endpoint = "https://${builtins.head cfg.actief.attic.hosts}/";
          allowed-hosts = cfg.actief.attic.hosts;
          storage = { type = "local"; path = "/var/lib/atticd/storage"; };
          garbage-collection.default-retention-period = "3 months";
        };
      };
    })
  ];
}
