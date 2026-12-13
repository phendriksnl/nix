# Matrix: Tuwunel (matrix.<domein>, homeserver) + Element web (chat.<domein>).
# server_name = homelab.domein (ligt vast zodra er gebruikers zijn!); ontdekking via .well-known op het kale
# domein, vóór de login. Federatie uit. Registreren alleen met het token uit sops (docs/UITROL.md).
{ config, lib, pkgs, ... }:
let
  cfg = config.homelab;
  tw = cfg.diensten.tuwunel;
  el = cfg.diensten.element;
  matrixUrl = "https://${builtins.head cfg.actief.tuwunel.hosts}";
  element = pkgs.element-web.override {
    conf = {
      default_server_config."m.homeserver" = { base_url = matrixUrl; server_name = cfg.domein; };
      disable_custom_urls = true;
      disable_guests = true;
      brand = "Element (${cfg.domein})";
    };
  };
in
{
  config = lib.mkMerge [
    {
      homelab.diensten.tuwunel = {
        enable = lib.mkDefault cfg.standaardDiensten;
        sub = "matrix";
        poort = 6167;
        auth = "geen"; # Matrix-clients loggen zelf in
        paden = [ "/var/lib/private/tuwunel" ]; # DynamicUser: /var/lib/tuwunel is een symlink
        tegel = { titel = "Matrix"; icoon = "si:matrix"; };
      };
      homelab.diensten.element = {
        enable = lib.mkDefault (cfg.standaardDiensten && tw.enable);
        sub = "chat";
        poort = 8981;
        auth = "geen"; # statische bestanden; inloggen gebeurt bij de homeserver
        tegel = { titel = "Chat"; icoon = "si:element"; };
      };
    }
    # Eigen mkIf op cfg.enable (hangt niet van homelab.diensten af): zonder homelab.enable geen 'start'-dienst.
    (lib.mkIf cfg.enable {
      # (Conditie in de waarde, niet in mkIf: anders hangt homelab.diensten van zichzelf af.)
      # Clients vinden de homeserver via het kale domein (geen login op deze paden).
      homelab.diensten.start.caddyExtra = lib.optionalString tw.enable ''
        handle /.well-known/matrix/client {
          header Content-Type application/json
          header Access-Control-Allow-Origin *
          respond `${builtins.toJSON { "m.homeserver".base_url = matrixUrl; }}`
        }
        handle /.well-known/matrix/server {
          header Content-Type application/json
          respond `${builtins.toJSON { "m.server" = "${builtins.head cfg.actief.tuwunel.hosts}:443"; }}`
        }
      '';
    })
    (lib.mkIf (cfg.enable && tw.enable) {
      sops.secrets."tuwunel/registratie" = { owner = config.services.matrix-tuwunel.user; restartUnits = [ "tuwunel.service" ]; };
      services.matrix-tuwunel = {
        enable = true;
        settings.global = {
          server_name = cfg.domein;
          address = [ "127.0.0.1" ];
          port = [ tw.poort ];
          allow_federation = false;
          allow_registration = true;
          registration_token_file = config.sops.secrets."tuwunel/registratie".path;
          trusted_servers = [ ];
        };
      };
    })
    (lib.mkIf (cfg.enable && el.enable) {
      services.caddy.virtualHosts.":${toString el.poort}".extraConfig = ''
        bind 127.0.0.1
        root * ${element}
        file_server
      '';
    })
  ];
}
