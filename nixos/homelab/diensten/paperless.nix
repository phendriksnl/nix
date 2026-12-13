# Paperless-ngx (papier.<domein>): documentarchief met OCR. Inloggen alleen via Authelia-OIDC
# (allauth; account bij eerste login). Beheerrechten eenmalig geven: zie docs/UITROL.md.
{ config, lib, ... }:
let
  cfg = config.homelab;
  d = cfg.diensten.paperless;
  host = builtins.head cfg.actief.paperless.hosts;
  providers = secret: builtins.toJSON {
    openid_connect = {
      OAUTH_PKCE_ENABLED = true;
      APPS = [{
        provider_id = "authelia";
        name = "Authelia";
        client_id = "paperless";
        inherit secret;
        settings = {
          server_url = "https://auth.${cfg.domein}/.well-known/openid-configuration";
          token_auth_method = "client_secret_post";
        };
      }];
    };
  };
in
{
  config = lib.mkMerge [
    {
      homelab.diensten.paperless = {
        enable = lib.mkDefault cfg.standaardDiensten;
        sub = "papier";
        poort = 28981;
        auth = "oidc";
        db = true;
        oidc = {
          redirectPaden = [ "/accounts/oidc/authelia/login/callback/" ];
          authMethode = "client_secret_post";
        };
        paden = [ "/var/lib/paperless" ];
        tegel = { titel = "Papier"; icoon = "si:paperlessngx"; };
      };
    }
    (lib.mkIf (cfg.enable && d.enable) {
      sops.templates."paperless.env" = {
        owner = "paperless";
        # Enkele quotes: systemd neemt de JSON dan letterlijk over.
        content = "PAPERLESS_SOCIALACCOUNT_PROVIDERS='${providers config.sops.placeholder."authelia/oidc/paperless"}'\n";
        restartUnits = [ "paperless-web.service" ];
      };
      services.paperless = {
        enable = true;
        address = "127.0.0.1";
        port = d.poort;
        domain = host;
        database.createLocally = true;
        environmentFile = config.sops.templates."paperless.env".path;
        settings = {
          PAPERLESS_URL = "https://${host}";
          PAPERLESS_OCR_LANGUAGE = "nld+eng";
          PAPERLESS_APPS = "allauth.socialaccount.providers.openid_connect";
          PAPERLESS_DISABLE_REGULAR_LOGIN = true;
          PAPERLESS_REDIRECT_LOGIN_TO_SSO = true;
          PAPERLESS_SOCIAL_AUTO_SIGNUP = true;
          PAPERLESS_ACCOUNT_ALLOW_SIGNUPS = false;
          PAPERLESS_USE_X_FORWARD_HOST = true;
          PAPERLESS_USE_X_FORWARD_PORT = true;
          PAPERLESS_PROXY_SSL_HEADER = [ "HTTP_X_FORWARDED_PROTO" "https" ];
        };
      };
      # Met lokale database zet de module PrivateNetwork aan; de webdienst moet Authelia (OIDC) kunnen bereiken.
      systemd.services.paperless-web.serviceConfig.PrivateNetwork = lib.mkForce false;
    })
  ];
}
