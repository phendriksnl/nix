# Vaultwarden (kluis.<domein>): wachtwoordkluis. De clients (apps, extensie) praten direct met de API, dus
# geen login ervoor; alleen /admin zit achter Authelia (homelab_admins) én het admin-token.
# Registratie dicht; nieuwe gebruikers via uitnodiging in /admin (zonder mail: daarna zelf registreren).
{ config, lib, ... }:
let
  cfg = config.homelab;
  d = cfg.diensten.vaultwarden;
  host = builtins.head cfg.actief.vaultwarden.hosts;
in
{
  config = lib.mkMerge [
    {
      homelab.diensten.vaultwarden = {
        enable = lib.mkDefault cfg.standaardDiensten;
        sub = "kluis";
        poort = 8222;
        auth = "forward";
        forwardPaden = [ "/admin*" ];
        groep = "homelab_admins";
        # Echt client-IP (via de vertrouwde gateway) voor Vaultwardens inlog-rate-limit.
        caddyExtra = "request_header X-Real-IP {client_ip}";
        paden = [ "/var/lib/vaultwarden" ];
        tegel = { titel = "Kluis"; icoon = "si:vaultwarden"; };
      };
    }
    (lib.mkIf (cfg.enable && d.enable) {
      sops.secrets."vaultwarden/admin" = { };
      sops.templates."vaultwarden.env" = {
        content = "ADMIN_TOKEN=${config.sops.placeholder."vaultwarden/admin"}\n";
        restartUnits = [ "vaultwarden.service" ];
      };
      services.vaultwarden = {
        enable = true;
        environmentFile = [ config.sops.templates."vaultwarden.env".path ];
        config = {
          DOMAIN = "https://${host}";
          ROCKET_ADDRESS = "127.0.0.1";
          ROCKET_PORT = d.poort;
          SIGNUPS_ALLOWED = false;
          INVITATIONS_ALLOWED = true;
          SHOW_PASSWORD_HINT = false;
          IP_HEADER = "X-Real-IP"; # gezet door Caddy, niet door de client
        };
      };
    })
  ];
}
