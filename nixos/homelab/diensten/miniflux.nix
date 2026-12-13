# Miniflux (rss.<domein>): RSS-lezer, inloggen alleen via Authelia-OIDC (account bij eerste login).
{ config, lib, ... }:
let
  cfg = config.homelab;
  d = cfg.diensten.miniflux;
  host = builtins.head cfg.actief.miniflux.hosts;
in
{
  config = lib.mkMerge [
    {
      homelab.diensten.miniflux = {
        enable = lib.mkDefault cfg.standaardDiensten;
        sub = "rss";
        poort = 8081;
        auth = "oidc";
        db = true;
        oidc.redirectPaden = [ "/oauth2/oidc/callback" ];
        tegel = { titel = "RSS"; icoon = "si:miniflux"; };
      };
    }
    (lib.mkIf (cfg.enable && d.enable) {
      # DynamicUser: geheim via een EnvironmentFile dat systemd als root inleest.
      sops.templates."miniflux.env" = {
        content = "OAUTH2_CLIENT_SECRET=${config.sops.placeholder."authelia/oidc/miniflux"}\n";
        restartUnits = [ "miniflux.service" ];
      };
      services.miniflux = {
        enable = true;
        config = {
          LISTEN_ADDR = "127.0.0.1:${toString d.poort}";
          BASE_URL = "https://${host}/";
          CREATE_ADMIN = 0;
          DISABLE_LOCAL_AUTH = 1;
          OAUTH2_PROVIDER = "oidc";
          OAUTH2_CLIENT_ID = "miniflux";
          OAUTH2_REDIRECT_URL = "https://${host}/oauth2/oidc/callback";
          OAUTH2_OIDC_DISCOVERY_ENDPOINT = "https://auth.${cfg.domein}";
          OAUTH2_OIDC_PROVIDER_NAME = "Authelia";
          OAUTH2_USER_CREATION = 1;
        };
      };
      systemd.services.miniflux.serviceConfig.EnvironmentFile = [ config.sops.templates."miniflux.env".path ];
    })
  ];
}
