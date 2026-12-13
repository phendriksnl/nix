# Back-up van alle datamappen van actieve diensten + database-dumps, dagelijks.
# Doel: homelab.backup.repository (standaard lokaal; later naar PBS/elders). Geheim: restic/wachtwoord.
{ config, lib, ... }:
let cfg = config.homelab;
in
{
  config = lib.mkIf cfg.enable {
    sops.secrets."restic/wachtwoord".restartUnits = [ "restic-backups-homelab.service" ];

    services.restic.backups.homelab = {
      repository = cfg.backup.repository;
      passwordFile = config.sops.secrets."restic/wachtwoord".path;
      initialize = true;
      paths = lib.unique (lib.concatMap (d: d.paden) (builtins.attrValues cfg.actief)
        ++ lib.optional config.services.postgresqlBackup.enable "/var/backup/postgresql");
      timerConfig = { OnCalendar = "03:30"; Persistent = true; };
      pruneOpts = [ "--keep-daily 7" "--keep-weekly 5" "--keep-monthly 12" ];
    };
  };
}
