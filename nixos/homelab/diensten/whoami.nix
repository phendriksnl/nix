# Rookproef: whoami.<domein> achter de login; laat zien wie er ingelogd is. Standaard uit.
{ config, lib, ... }:
let d = config.homelab.diensten.whoami;
in
{
  config = lib.mkMerge [
    { homelab.diensten.whoami = { enable = lib.mkDefault false; poort = 8999; tegel.titel = "Wie ben ik"; }; }
    (lib.mkIf (config.homelab.enable && d.enable) {
      # Op poort, niet op host: reverse_proxy geeft de originele Host (whoami.<domein>) door.
      services.caddy.virtualHosts.":8999".extraConfig = ''
        bind 127.0.0.1
        respond "Ingelogd als {header.Remote-User} ({header.Remote-Groups})"
      '';
    })
  ];
}
