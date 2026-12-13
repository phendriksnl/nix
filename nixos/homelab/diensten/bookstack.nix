# BookStack (wiki.<domein>): wiki/documentatie. Inloggen via Authelia-OIDC; homelab_admins = BookStack-admin.
# Geen nginx: Caddy praat op 127.0.0.1:8082 direct met PHP-FPM. Database: MariaDB (BookStack kent geen PostgreSQL).
{ config, lib, pkgs, ... }:
let
  cfg = config.homelab;
  d = cfg.diensten.bookstack;
  host = builtins.head cfg.actief.bookstack.hosts;
  bs = config.services.bookstack;
in
{
  config = lib.mkMerge [
    {
      homelab.diensten.bookstack = {
        enable = lib.mkDefault cfg.standaardDiensten;
        sub = "wiki";
        poort = 8082;
        auth = "oidc";
        oidc.redirectPaden = [ "/oidc/callback" ];
        paden = [ "/var/lib/bookstack" "/var/backup/mysql" ];
        tegel = { titel = "Wiki"; icoon = "si:bookstack"; };
      };
    }
    (lib.mkIf (cfg.enable && d.enable) {
      sops.secrets."bookstack/app-key" = { owner = bs.user; restartUnits = [ "phpfpm-bookstack.service" ]; };
      sops.secrets."bookstack/oidc" = { key = "authelia/oidc/bookstack"; owner = bs.user; restartUnits = [ "phpfpm-bookstack.service" ]; };

      # Groepssync koppelt rollen op external_auth_id: homelab_admins = Admin, homelab_users = Editor (idempotent).
      systemd.services.bookstack-rollen = {
        description = "BookStack: rollen koppelen aan LLDAP-groepen";
        after = [ "bookstack-setup.service" "mysql.service" ];
        requires = [ "mysql.service" ];
        wantedBy = [ "multi-user.target" ];
        serviceConfig = { Type = "oneshot"; RemainAfterExit = true; };
        script = ''
          ${config.services.mysql.package}/bin/mysql bookstack -e "
            UPDATE roles SET external_auth_id = 'homelab_admins' WHERE system_name = 'admin';
            UPDATE roles SET external_auth_id = 'homelab_users' WHERE display_name = 'Editor' AND system_name = ''';"
        '';
      };

      services.bookstack = {
        enable = true;
        hostname = host;
        settings = {
          APP_URL = "https://${host}";
          APP_KEY_FILE = config.sops.secrets."bookstack/app-key".path;
          DB_DATABASE = "bookstack";
          DB_USERNAME = "bookstack";
          DB_SOCKET = "/run/mysqld/mysqld.sock";
          AUTH_METHOD = "oidc";
          AUTH_AUTO_INITIATE = true;
          OIDC_NAME = "Authelia";
          OIDC_DISPLAY_NAME_CLAIMS = "name";
          OIDC_CLIENT_ID = "bookstack";
          OIDC_CLIENT_SECRET_FILE = config.sops.secrets."bookstack/oidc".path;
          OIDC_ISSUER = "https://auth.${cfg.domein}";
          OIDC_ISSUER_DISCOVER = true;
          OIDC_USER_TO_GROUPS = true;
          OIDC_GROUPS_CLAIM = "groups";
          OIDC_ADDITIONAL_SCOPES = "groups";
          OIDC_REMOVE_FROM_GROUPS = true;
          APP_PROXIES = "127.0.0.1";
          # Afbeeldingen via PHP (met rechtencheck): Caddy kan niet in /var/lib/bookstack (0710).
          STORAGE_TYPE = "local_secure";
        };
      };
      # Caddy mag de PHP-FPM-socket gebruiken.
      services.phpfpm.pools.bookstack.settings."listen.group" = lib.mkForce config.services.caddy.group;
      services.caddy.virtualHosts.":${toString d.poort}".extraConfig = ''
        bind 127.0.0.1
        root * ${bs.package}/public
        php_fastcgi unix/${config.services.phpfpm.pools.bookstack.socket}
        file_server
      '';

      services.mysql = {
        enable = true;
        package = lib.mkDefault pkgs.mariadb;
        settings.mysqld.character-set-server = "utf8mb4";
        ensureDatabases = [ "bookstack" ];
        ensureUsers = [{ name = "bookstack"; ensurePermissions."bookstack.*" = "ALL PRIVILEGES"; }];
      };
      services.mysqlBackup = { enable = true; databases = [ "bookstack" ]; location = "/var/backup/mysql"; };
    })
  ];
}
