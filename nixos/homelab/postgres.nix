# Eén PostgreSQL voor alle diensten met db = true: database + rol met dezelfde naam (peer-auth via socket).
{ config, lib, pkgs, ... }:
let
  cfg = config.homelab;
  dbDiensten = builtins.attrNames (lib.filterAttrs (_: d: d.db) cfg.actief);
in
{
  config = lib.mkIf (cfg.enable && dbDiensten != [ ]) {
    services.postgresql = {
      enable = true;
      package = pkgs.postgresql_17;
      ensureDatabases = dbDiensten;
      ensureUsers = map (n: { name = n; ensureDBOwnership = true; }) dbDiensten;
    };
    # Dagelijkse dump; restic neemt /var/backup/postgresql mee.
    services.postgresqlBackup = {
      enable = true;
      databases = dbDiensten;
    };
  };
}
