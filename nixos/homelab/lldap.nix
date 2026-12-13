# Gebruikers en groepen (LLDAP). Admin-UI op ldap.<domein>, alleen voor homelab_admins.
# Geheimen: lldap/admin (gebruiker admin), lldap/authelia (alleen-lezen bind-gebruiker voor Authelia).
# lldap-inrichten zorgt (idempotent) voor de groepen homelab_admins/homelab_users en gebruiker authelia.
{ config, lib, pkgs, ... }:
let
  cfg = config.homelab;
  baseDn = lib.concatMapStringsSep "," (d: "dc=${d}") (lib.splitString "." cfg.domein);
in
{
  config = lib.mkIf cfg.enable {
    homelab.diensten.ldap = {
      poort = 17170;
      auth = "forward";
      groep = "homelab_admins";
      paden = [ "/var/lib/private/lldap" ];
      tegel = { titel = "Gebruikers"; icoon = "si:ldap"; };
    };

    sops.secrets."lldap/admin" = { };
    sops.secrets."lldap/authelia" = { };

    services.lldap = {
      enable = true;
      settings = {
        ldap_host = "127.0.0.1";
        ldap_port = 3890;
        http_host = "127.0.0.1";
        http_port = 17170;
        http_url = "https://ldap.${cfg.domein}";
        ldap_base_dn = baseDn;
        ldap_user_pass_file = "/run/credentials/lldap.service/admin";
        # sops is de bron: bij elke start wordt het admin-wachtwoord uit het bestand gezet.
        force_ldap_user_pass_reset = "always";
      };
    };
    systemd.services.lldap.serviceConfig.LoadCredential = [ "admin:${config.sops.secrets."lldap/admin".path}" ];

    systemd.services.lldap-inrichten = {
      description = "LLDAP: groepen en Authelia-bind-gebruiker aanmaken";
      after = [ "lldap.service" ];
      requires = [ "lldap.service" ];
      wantedBy = [ "multi-user.target" ];
      path = [ pkgs.lldap-cli pkgs.curl pkgs.jq pkgs.gnugrep ];
      environment.LLDAP_HTTPURL = "http://127.0.0.1:17170";
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        LoadCredential = [
          "admin:${config.sops.secrets."lldap/admin".path}"
          "authelia:${config.sops.secrets."lldap/authelia".path}"
        ];
      };
      script = ''
        export LLDAP_PASSWORD="$(cat "$CREDENTIALS_DIRECTORY/admin")"
        for _ in $(seq 30); do curl -sf "$LLDAP_HTTPURL/health" >/dev/null && break; sleep 1; done

        groepen="$(lldap-cli group list)"
        for g in homelab_admins homelab_users; do
          grep -qx "$g" <<<"$groepen" || lldap-cli group add "$g"
        done

        if ! lldap-cli user list uid | grep -qx authelia; then
          lldap-cli user add authelia "authelia@${cfg.domein}" -p "$(cat "$CREDENTIALS_DIRECTORY/authelia")"
        fi
        lldap-cli user group add authelia lldap_strict_readonly || true
      '';
    };
  };
}
