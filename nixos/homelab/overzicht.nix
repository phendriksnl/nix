# Startpagina (Glance, start.<domein>) en statuspagina (Gatus, status.<domein>), allebei automatisch
# gevuld met de actieve diensten. Gatus controleert de lokale upstream (niet via de login).
{ config, lib, ... }:
let
  cfg = config.homelab;
  diensten = lib.filterAttrs (n: _: n != "start" && n != "status") cfg.actief;
in
{
  config = lib.mkIf cfg.enable {
    homelab.diensten.start = { poort = 8280; tegel.titel = "Start"; };
    homelab.diensten.status = { poort = 8380; tegel.titel = "Status"; };

    services.glance = {
      enable = true;
      settings = {
        server = { host = "127.0.0.1"; port = 8280; };
        pages = [{
          name = "Homelab";
          columns = [{
            size = "full";
            widgets = [{
              type = "monitor";
              title = "Diensten";
              cache = "1m";
              sites = lib.mapAttrsToList (_: d: {
                title = d.tegel.titel;
                url = "https://${d.sub}.${cfg.domein}";
                check-url = "http://${d.upstream}:${toString d.poort}";
                icon = d.tegel.icoon;
              }) diensten;
            }];
          }];
        }];
      };
    };

    services.gatus = {
      enable = true;
      settings = {
        web = { address = "127.0.0.1"; port = 8380; };
        endpoints = lib.mapAttrsToList (naam: d: {
          name = d.tegel.titel;
          group = "homelab";
          url = "http://${d.upstream}:${toString d.poort}";
          interval = "1m";
          conditions = [ "[CONNECTED] == true" ];
        }) diensten;
      };
    };
  };
}
