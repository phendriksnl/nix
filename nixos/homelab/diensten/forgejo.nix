# Forgejo (git.<domein>): login alleen via Authelia-OIDC (gebruiker wordt bij eerste login aangemaakt,
# homelab_admins = Forgejo-beheerder). SSH op LAN-poort 2222. Actions-runner met podman-containers
# (labels ubuntu-latest, nixos).
{ config, lib, pkgs, ... }:
let
  cfg = config.homelab;
  d = cfg.diensten.forgejo;
  host = builtins.head cfg.actief.forgejo.hosts; # alleen gebruikt als de dienst aan staat
  fj = config.services.forgejo;
  forgejoCli = "${fj.package}/bin/forgejo --work-path ${fj.stateDir}";
in
{
  config = lib.mkMerge [
    {
      homelab.diensten.forgejo = {
        enable = lib.mkDefault cfg.standaardDiensten;
        sub = "git";
        poort = 3000;
        auth = "oidc";
        db = true;
        oidc.redirectPaden = [ "/user/oauth2/authelia/callback" ];
        lanPoorten = [ 2222 ];
        paden = [ "/var/lib/forgejo" ];
        tegel = { titel = "Git"; icoon = "si:forgejo"; };
      };
    }
    (lib.mkIf (cfg.enable && d.enable) {
      sops.secrets."forgejo/oidc" = {
        key = "authelia/oidc/forgejo";
        owner = "forgejo";
        restartUnits = [ "forgejo-oidc.service" ];
      };

      services.forgejo = {
        enable = true;
        database.type = "postgres";
        lfs.enable = true;
        settings = {
          server = {
            DOMAIN = host;
            ROOT_URL = "https://${host}/";
            HTTP_ADDR = "127.0.0.1";
            HTTP_PORT = d.poort;
            START_SSH_SERVER = true;
            SSH_PORT = 2222;
            SSH_LISTEN_PORT = 2222;
            SSH_DOMAIN = lib.mkDefault host;
          };
          service = {
            DISABLE_REGISTRATION = false; # nodig voor automatische aanmaak via OIDC
            ALLOW_ONLY_EXTERNAL_REGISTRATION = true;
            SHOW_REGISTRATION_BUTTON = false;
          };
          oauth2_client = {
            ENABLE_AUTO_REGISTRATION = true;
            USERNAME = "preferred_username";
            ACCOUNT_LINKING = "login"; # koppelen aan bestaand account alleen met dat wachtwoord
          };
          openid.ENABLE_OPENID_SIGNIN = false;
          session.COOKIE_SECURE = true;
          actions.ENABLED = true;
        };
      };

      # Authelia als OIDC-bron in Forgejo (idempotent: toevoegen of bijwerken).
      systemd.services.forgejo-oidc = {
        description = "Forgejo: Authelia-OIDC-bron inrichten";
        after = [ "forgejo.service" ];
        requires = [ "forgejo.service" ];
        wantedBy = [ "multi-user.target" ];
        serviceConfig = { Type = "oneshot"; RemainAfterExit = true; User = "forgejo"; Group = "forgejo"; };
        environment = { FORGEJO_WORK_DIR = fj.stateDir; FORGEJO_CUSTOM = fj.customDir; };
        path = [ pkgs.gawk pkgs.coreutils ];
        script = ''
          id=$(${forgejoCli} admin auth list --vertical-bars | awk -F'|' '{gsub(/[[:space:]]/,"")} $2 == "authelia" {print $1}')
          args=(--name authelia --provider openidConnect --key forgejo
            --secret "$(cat ${config.sops.secrets."forgejo/oidc".path})"
            --auto-discover-url https://auth.${cfg.domein}/.well-known/openid-configuration
            --scopes openid --scopes profile --scopes email --scopes groups
            --group-claim-name groups --admin-group homelab_admins --skip-local-2fa)
          if [ -z "$id" ]; then
            ${forgejoCli} admin auth add-oauth "''${args[@]}"
          else
            ${forgejoCli} admin auth update-oauth --id "$id" "''${args[@]}"
          fi
        '';
      };

      # Runner-token: door Forgejo zelf gemaakt, nooit in git.
      systemd.services.forgejo-runner-token = {
        description = "Forgejo: registratietoken voor de Actions-runner";
        after = [ "forgejo.service" ];
        requires = [ "forgejo.service" ];
        serviceConfig = { Type = "oneshot"; RemainAfterExit = true; User = "forgejo"; Group = "forgejo"; UMask = "0077"; };
        environment = { FORGEJO_WORK_DIR = fj.stateDir; FORGEJO_CUSTOM = fj.customDir; };
        script = ''
          [ -s ${fj.stateDir}/runner-token ] || \
            echo "TOKEN=$(${forgejoCli} actions generate-runner-token)" > ${fj.stateDir}/runner-token
        '';
      };

      services.gitea-actions-runner = {
        package = pkgs.forgejo-runner;
        instances.homelab = {
          enable = true;
          name = config.networking.hostName;
          url = "https://${host}"; # ook vanuit de job-containers bereikbaar
          tokenFile = "${fj.stateDir}/runner-token";
          # Workflows in podman-containers: geen toegang tot de host of diensten op 127.0.0.1.
          labels = [
            "ubuntu-latest:docker://node:22-bookworm"
            "nixos:docker://nixos/nix:latest"
          ];
          # Nooit de podman-socket of privileged-modus in een job (dat is root op de host).
          settings.container = { docker_host = "-"; privileged = false; valid_volumes = [ ]; };
        };
      };
      virtualisation.podman = { enable = true; dockerCompat = true; dockerSocket.enable = true; };
      systemd.services.gitea-runner-homelab = {
        after = [ "forgejo-runner-token.service" ];
        requires = [ "forgejo-runner-token.service" ];
      };
    })
  ];
}
