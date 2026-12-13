# Gebruikers en groepen (LLDAP). Admin-UI op lldap.<domein>, alleen voor homelab_admins.
# Geheimen: lldap/admin (gebruiker admin), lldap/authelia (alleen-lezen bind-gebruiker voor Authelia).
# lldap-inrichten zorgt (idempotent) voor de groepen homelab_admins/homelab_users en gebruiker authelia.
{ config, lib, pkgs, ... }:
let
  cfg = config.homelab;
  baseDn = lib.concatMapStringsSep "," (d: "dc=${d}") (lib.splitString "." cfg.domein);
in
{
  config = lib.mkIf cfg.enable {
    homelab.diensten.lldap = {
      poort = 17170;
      auth = "forward";
      groep = "homelab_admins";
      paden = [ "/var/lib/private/lldap" ];
      tegel = { titel = "Gebruikers"; icoon = "si:ldap"; };
    };

    sops.secrets."lldap/admin".restartUnits = [ "lldap.service" "lldap-inrichten.service" ];
    sops.secrets."lldap/authelia".restartUnits = [ "lldap-inrichten.service" ];

    services.lldap = {
      enable = true;
      settings = {
        ldap_host = "127.0.0.1";
        ldap_port = 3890;
        http_host = "127.0.0.1";
        http_port = 17170;
        http_url = "https://lldap.${cfg.domein}";
        ldap_base_dn = baseDn;
        ldap_user_pass_file = "/run/credentials/lldap.service/admin";
        # sops is de bron: bij elke start wordt het admin-wachtwoord uit het bestand gezet.
        force_ldap_user_pass_reset = "always";
      };
    };
    systemd.services.lldap.serviceConfig = {
      LoadCredential = [ "admin:${config.sops.secrets."lldap/admin".path}" ];
      # Na de eerste boot (nog geen host-sleutel in sops) vanzelf herstellen zodra geheimen er zijn.
      Restart = "on-failure";
      RestartSec = 10;
    };

    systemd.services.lldap-inrichten = {
      description = "LLDAP: groepen en Authelia-bind-gebruiker aanmaken";
      after = [ "lldap.service" ];
      requires = [ "lldap.service" ];
      wantedBy = [ "multi-user.target" ];
      path = [ pkgs.curl pkgs.jq pkgs.openldap pkgs.coreutils ];
      environment = {
        LLDAP_URL = "http://127.0.0.1:17170";
        LDAP_URI = "ldap://127.0.0.1:3890";
        BASE_DN = baseDn;
        DOMEIN = cfg.domein;
        ADMIN_WW_BESTAND = "%d/admin";
        AUTHELIA_WW_BESTAND = "%d/authelia";
        WERKMAP = "%t/lldap-inrichten";
      };
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        DynamicUser = true;
        RuntimeDirectory = "lldap-inrichten";
        RuntimeDirectoryMode = "0700";
        LoadCredential = [
          "admin:${config.sops.secrets."lldap/admin".path}"
          "authelia:${config.sops.secrets."lldap/authelia".path}"
        ];
      };
      # Geen wachtwoorden/tokens in argv (zie het script).
      script = builtins.readFile ./lldap-inrichten.sh;
    };
  };
}
