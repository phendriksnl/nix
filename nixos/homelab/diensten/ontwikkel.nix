# Ontwikkelen in de browser, voor homelab_admins (achter Authelia): opencode (code.<domein>, agent met web-UI)
# en code-server (ide.<domein>, VS Code). Beide draaien als gewone gebruiker "ontwikkel" met de dev-pakketten
# uit pakketten/dev.nix (de flake zet homelab.ontwikkel.*). ori: geen publieke bron, nog niet verpakt.
{ config, lib, pkgs, ... }:
let
  inherit (lib) mkOption types;
  cfg = config.homelab;
  oc = cfg.diensten.opencode;
  cs = cfg.diensten.code-server;
  aan = cfg.enable && (oc.enable || cs.enable);
in
{
  options.homelab.ontwikkel = {
    pakketten = mkOption {
      type = types.listOf types.package;
      default = [ ];
      description = "Pakketten voor gebruiker ontwikkel (de flake geeft pakketten/dev.nix mee).";
    };
    opencode = mkOption {
      type = types.package;
      default = pkgs.opencode;
      defaultText = lib.literalExpression "pkgs.opencode";
      description = "opencode-pakket (de flake geeft de unstable-versie mee).";
    };
  };

  config = lib.mkMerge [
    {
      homelab.diensten.opencode = {
        alleenCaddy = true;
        enable = lib.mkDefault cfg.standaardDiensten;
        sub = "code";
        poort = 4096;
        groep = "homelab_admins";
        paden = [ "/home/ontwikkel" ];
        tegel = { titel = "opencode"; icoon = "si:gnubash"; };
      };
      homelab.diensten.code-server = {
        alleenCaddy = true;
        enable = lib.mkDefault cfg.standaardDiensten;
        sub = "ide";
        poort = 4444;
        groep = "homelab_admins";
        tegel = { titel = "IDE"; icoon = "si:vscodium"; };
      };
    }
    (lib.mkIf aan {
      users.groups.ontwikkel = { };
      users.users.ontwikkel = {
        isNormalUser = true;
        group = "ontwikkel";
        home = "/home/ontwikkel";
        packages = cfg.ontwikkel.pakketten ++ [ cfg.ontwikkel.opencode ];
      };
    })
    (lib.mkIf (cfg.enable && oc.enable) {
      systemd.services.opencode = {
        description = "opencode-server (API + web-UI)";
        wantedBy = [ "multi-user.target" ];
        after = [ "network-online.target" ];
        wants = [ "network-online.target" ];
        path = cfg.ontwikkel.pakketten ++ [ pkgs.git pkgs.bash pkgs.coreutils ];
        serviceConfig = {
          User = "ontwikkel";
          Group = "ontwikkel";
          WorkingDirectory = "/home/ontwikkel";
          ExecStart = "${cfg.ontwikkel.opencode}/bin/opencode serve --hostname 127.0.0.1 --port ${toString oc.poort}";
          Restart = "on-failure";
          RestartSec = 5;
        };
      };
    })
    (lib.mkIf (cfg.enable && cs.enable) {
      services.code-server = {
        enable = true;
        user = "ontwikkel";
        group = "ontwikkel";
        host = "127.0.0.1";
        port = cs.poort;
        auth = "none"; # Authelia (forward, homelab_admins) staat ervoor
        disableTelemetry = true;
        disableUpdateCheck = true;
        extraPackages = cfg.ontwikkel.pakketten;
      };
    })
  ];
}
