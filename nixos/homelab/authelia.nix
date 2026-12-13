# Login voor alles: Authelia met LLDAP als gebruikersbron. Wordt later ook de centrale login buiten
# deze machine (vervangt Kanidm), daarom alles afgeleid van homelab.domein.
#   - auth = "oidc":    OIDC-client <naam>, alleen toegankelijk voor groep <groep> (homelab.auth.beleid)
#   - auth = "forward": access_control-regel op <sub>.<domein> voor groep <groep> (homelab.auth.beleid)
# Geheimen (sops): authelia/{jwt,sessie,opslag,oidc-hmac,oidc-sleutel} en per OIDC-dienst
# authelia/oidc/<naam> (plat client-secret; de dienst leest dezelfde sleutel met eigen eigenaar).
{ config, lib, ... }:
let
  cfg = config.homelab;
  baseDn = lib.concatMapStringsSep "," (d: "dc=${d}") (lib.splitString "." cfg.domein);
  eigenaar = { owner = "authelia-main"; restartUnits = [ "authelia-main.service" ]; };

  oidcDiensten = lib.filterAttrs (_: d: d.auth == "oidc") cfg.actief;
  forwardDiensten = lib.filterAttrs (_: d: d.auth == "forward") cfg.actief;
  heeftOidc = oidcDiensten != { };
in
{
  config = lib.mkIf cfg.enable {
    homelab.diensten.auth = {
      poort = 9091;
      auth = "geen";
      paden = [ "/var/lib/authelia-main" ];
      tegel = { titel = "Inloggen"; icoon = "si:authelia"; };
    };

    sops.secrets = {
      "authelia/jwt" = eigenaar;
      "authelia/sessie" = eigenaar;
      "authelia/opslag" = eigenaar;
      "authelia/oidc-hmac" = eigenaar;
      "authelia/oidc-sleutel" = eigenaar;
      # Wachtwoord van de alleen-lezen bind-gebruiker 'authelia' (zie lldap.nix: lldap-inrichten).
      "authelia/ldap" = eigenaar // { key = "lldap/authelia"; };
    } // lib.mapAttrs' (naam: _: lib.nameValuePair "authelia/oidc/${naam}" eigenaar)
      (lib.filterAttrs (_: d: !d.oidc.publiek) oidcDiensten);

    services.authelia.instances.main = {
      enable = true;
      secrets = {
        jwtSecretFile = config.sops.secrets."authelia/jwt".path;
        sessionSecretFile = config.sops.secrets."authelia/sessie".path;
        storageEncryptionKeyFile = config.sops.secrets."authelia/opslag".path;
        # OIDC alleen aan als er een OIDC-dienst is: Authelia weigert te starten met nul clients.
        oidcHmacSecretFile = if heeftOidc then config.sops.secrets."authelia/oidc-hmac".path else null;
        oidcIssuerPrivateKeyFile = if heeftOidc then config.sops.secrets."authelia/oidc-sleutel".path else null;
      };
      environmentVariables = {
        AUTHELIA_AUTHENTICATION_BACKEND_LDAP_PASSWORD_FILE = config.sops.secrets."authelia/ldap".path;
        # Maakt {{ secret "pad" }} in de config mogelijk (client-secrets niet in de Nix-store).
        X_AUTHELIA_CONFIG_FILTERS = "template";
      };
      settings = {
        theme = "auto";
        server.address = "tcp://127.0.0.1:9091/";
        log.level = "info";

        authentication_backend.ldap = {
          implementation = "lldap";
          address = "ldap://127.0.0.1:3890";
          base_dn = baseDn;
          user = "uid=authelia,ou=people,${baseDn}";
        };
        # Bind-gebruiker is alleen-lezen: wachtwoord resetten gaat via LLDAP zelf.
        authentication_backend.password_reset.disable = true;

        # Ruime buffers: browsers sturen ook cookies van het bovenliggende domein mee (4 KB standaard gaf 431).
        server.buffers = { read = 65536; write = 65536; };

        session.cookies = [{
          domain = cfg.domein;
          authelia_url = "https://auth.${cfg.domein}";
        }];

        storage.local.path = "/var/lib/authelia-main/db.sqlite3";

        notifier = if cfg.mail.enable then {
          smtp = {
            address = "submission://${cfg.mail.host}:${toString cfg.mail.poort}";
            sender = cfg.mail.van;
          };
        } else {
          filesystem.filename = "/var/lib/authelia-main/meldingen.txt";
        };

        access_control = {
          default_policy = "deny";
          rules = lib.mapAttrsToList (_: d: {
            domain = d.hosts;
            subject = [ "group:${d.groep}" ];
            policy = cfg.auth.beleid;
          }) forwardDiensten;
        };

      } // lib.optionalAttrs heeftOidc {
        identity_providers.oidc = {
          authorization_policies = lib.mapAttrs (_: d: {
            default_policy = "deny";
            rules = [{ policy = cfg.auth.beleid; subject = "group:${d.groep}"; }];
          }) oidcDiensten;
          clients = lib.mapAttrsToList (naam: d: {
            client_id = naam;
            client_name = d.tegel.titel;
            authorization_policy = naam;
            redirect_uris = map (p: "https://${d.sub}.${cfg.domein}${p}") d.oidc.redirectPaden;
            scopes = [ "openid" "profile" "email" "groups" ];
          } // (if d.oidc.publiek then {
            # Publieke clients krijgen JWT-access-tokens met alleen hun eigen audience.
            audience = [ naam ];
            access_token_signed_response_alg = "RS256";
            grant_types = [ "authorization_code" "refresh_token" ];
            scopes = [ "openid" "profile" "email" "groups" "offline_access" ];
            public = true;
            token_endpoint_auth_method = "none";
            require_pkce = true;
            pkce_challenge_method = "S256";
          } else {
            client_secret = ''{{ secret "${config.sops.secrets."authelia/oidc/${naam}".path}" }}'';
            token_endpoint_auth_method = d.oidc.authMethode;
          })) oidcDiensten;
        };
      };
    };

    systemd.services.authelia-main = {
      after = [ "lldap-inrichten.service" ];
      wants = [ "lldap-inrichten.service" ];
    };
  };
}
