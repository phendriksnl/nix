# Verzamelsite (Glance) op het kale domein, dashboard.<domein> en start.<domein>: alle diensten als
# links + bereikbaarheid, eigen links en projecten (GitHub-repo's). Statuspagina (Gatus) op status.<domein>.
# Beide worden automatisch gevuld met de actieve diensten. Gatus controleert de lokale upstream (niet via de login).
{ config, lib, ... }:
let
  inherit (lib) mkOption types;
  cfg = config.homelab;
  ov = cfg.overzicht;
  diensten = lib.filterAttrs (n: _: n != "start") cfg.actief;
  url = d: "https://${builtins.head d.hosts}";
in
{
  options.homelab.overzicht = {
    links = mkOption {
      type = types.listOf (types.submodule {
        options = {
          titel = mkOption { type = types.str; };
          url = mkOption { type = types.str; };
          groep = mkOption { type = types.str; default = "Links"; };
        };
      });
      default = [ ];
      description = "Extra links op de verzamelsite (buiten deze machine), per groep.";
    };
    projecten = mkOption {
      type = types.listOf types.str;
      default = [ ];
      example = [ "phendriksnl/nix" ];
      description = "GitHub-repo's (eigenaar/naam) met hun issues, PR's en commits op de verzamelsite.";
    };
  };

  config = lib.mkIf cfg.enable {
    homelab.diensten.start = {
      poort = 8280;
      aliassen = [ "@" "dashboard" ];
      tegel = { titel = "Start"; icoon = "si:homeassistant"; };
    };
    homelab.diensten.status = { poort = 8380; tegel = { titel = "Status"; icoon = "si:statuspage"; }; };

    services.glance = {
      enable = true;
      settings = {
        server = { host = "127.0.0.1"; port = 8280; };
        branding.hide-footer = true;
        pages = [{
          name = cfg.domein;
          columns = [
            {
              size = "full";
              widgets = [
                { type = "search"; search-engine = "duckduckgo"; }
                {
                  type = "monitor";
                  title = "Diensten";
                  cache = "1m";
                  sites = lib.mapAttrsToList (_: d: {
                    title = d.tegel.titel;
                    url = url d;
                    # alleenCaddy-diensten zijn lokaal alleen voor Caddy: dan via de publieke URL controleren.
                    check-url = if d.alleenCaddy then url d
                      else "${if d.upstreamTls then "https" else "http"}://${d.upstream}:${toString d.poort}";
                    allow-insecure = d.upstreamTls; # eigen cert op loopback (Incus)
                    icon = d.tegel.icoon;
                  }) diensten;
                }
              ] ++ map (repo: {
                type = "repository";
                repository = repo;
                pull-requests-limit = 5;
                issues-limit = 5;
                commits-limit = 5;
              }) ov.projecten;
            }
            {
              size = "small";
              widgets = [{
                type = "bookmarks";
                groups = lib.mapAttrsToList (groep: ls: {
                  title = groep;
                  links = map (l: { title = l.titel; url = l.url; }) ls;
                }) (lib.groupBy (l: l.groep) ov.links);
              }];
            }
          ];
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
          url = if d.alleenCaddy then url d else "http://${d.upstream}:${toString d.poort}";
          interval = "1m";
          conditions = if d.alleenCaddy then [ "[STATUS] < 500" ] else [ "[CONNECTED] == true" ];
        }) (lib.filterAttrs (n: _: n != "status") diensten);
      };
    };
  };
}
