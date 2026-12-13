# The Lounge (irc.<domein>): IRC-client die verbonden blijft. Achter de login + eigen account
# (thelounge add <naam>, zie docs/UITROL.md).
{ config, lib, ... }:
let
  cfg = config.homelab;
  d = cfg.diensten.thelounge;
in
{
  config = lib.mkMerge [
    {
      homelab.diensten.thelounge = {
        enable = lib.mkDefault cfg.standaardDiensten;
        sub = "irc";
        poort = 9000;
        paden = [ "/var/lib/thelounge" ];
        tegel = { titel = "IRC"; icoon = "si:thelounge"; };
      };
    }
    (lib.mkIf (cfg.enable && d.enable) {
      services.thelounge = {
        enable = true;
        public = false;
        port = d.poort;
        # prefetch uit: anders haalt de server links uit de chat op (SSRF naar LAN/VM).
        extraConfig = { host = "127.0.0.1"; reverseProxy = true; prefetch = false; };
      };
    })
  ];
}
