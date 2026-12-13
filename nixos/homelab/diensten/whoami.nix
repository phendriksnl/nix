# Rookproef: whoami.<domein> achter de login; laat zien wie er ingelogd is. Standaard uit.
{ config, lib, ... }:
let d = config.homelab.diensten.whoami;
in
{
  config = lib.mkMerge [
    { homelab.diensten.whoami = { enable = lib.mkDefault false; poort = 8999; tegel.titel = "Wie ben ik"; }; }
    (lib.mkIf (config.homelab.enable && d.enable) {
      services.caddy.virtualHosts."http://127.0.0.1:8999".extraConfig = ''
        respond "Ingelogd als {header.Remote-User} ({header.Remote-Groups})"
      '';
    })
  ];
}
