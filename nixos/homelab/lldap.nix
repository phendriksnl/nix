# Gebruikers en groepen (LLDAP). Admin-UI op ldap.<domein>, alleen voor homelab_admins.
# Geheim: lldap/admin (wachtwoord van gebruiker admin).
{ config, lib, ... }:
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
  };
}
