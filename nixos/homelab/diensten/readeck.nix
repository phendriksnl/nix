# Readeck (lees.<domein>): later-lezen. Achter de login (forward) + eigen account in Readeck
# (eerste gebruiker: zie docs/UITROL.md).
{ config, lib, ... }:
let
  cfg = config.homelab;
  d = cfg.diensten.readeck;
  host = builtins.head cfg.actief.readeck.hosts;
in
{
  config = lib.mkMerge [
    {
      homelab.diensten.readeck = {
        enable = lib.mkDefault cfg.standaardDiensten;
        sub = "lees";
        poort = 8084;
        paden = [ "/var/lib/private/readeck" ];
        tegel = { titel = "Lezen"; icoon = "si:readdotcv"; };
      };
    }
    (lib.mkIf (cfg.enable && d.enable) {
      sops.secrets."readeck/sleutel" = { };
      sops.templates."readeck.env" = {
        content = "READECK_SECRET_KEY=${config.sops.placeholder."readeck/sleutel"}\n";
        restartUnits = [ "readeck.service" ];
      };
      services.readeck = {
        enable = true;
        environmentFile = config.sops.templates."readeck.env".path;
        settings.server = {
          host = "127.0.0.1";
          port = d.poort;
          allowed_hosts = [ host ];
          trusted_proxies = [ "127.0.0.1" ];
        };
      };
    })
  ];
}
