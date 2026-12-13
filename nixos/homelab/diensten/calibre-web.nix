# Calibre-Web (boeken.<domein>): achter de login; Authelia-gebruikersnaam (Remote-User) logt direct in.
# De gebruiker moet in Calibre-Web bestaan met dezelfde naam; bibliotheek kiezen in de UI (docs/UITROL.md).
{ config, lib, ... }:
let
  cfg = config.homelab;
  d = cfg.diensten.calibre-web;
in
{
  config = lib.mkMerge [
    {
      homelab.diensten.calibre-web = {
        alleenCaddy = true;
        enable = lib.mkDefault cfg.standaardDiensten;
        sub = "boeken";
        poort = 8083;
        paden = [ "/var/lib/calibre-web" "/var/lib/calibre-bibliotheek" ];
        tegel = { titel = "Boeken"; icoon = "si:calibreweb"; };
      };
    }
    (lib.mkIf (cfg.enable && d.enable) {
      services.calibre-web = {
        enable = true;
        listen = { ip = "127.0.0.1"; port = d.poort; };
        options = {
          reverseProxyAuth = { enable = true; header = "Remote-User"; };
          enableBookUploading = true;
        };
      };
      # De unit is ProtectSystem=strict; zonder dit is de bibliotheek alleen-lezen (uploaden faalt).
      systemd.services.calibre-web.serviceConfig.ReadWritePaths = [ "/var/lib/calibre-bibliotheek" ];
      systemd.tmpfiles.rules = [ "d /var/lib/calibre-bibliotheek 0750 calibre-web calibre-web -" ];
    })
  ];
}
