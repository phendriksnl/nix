# De optieboom homelab.*: elke dienst beschrijft zich in homelab.diensten.<naam>; de basismodules
# (caddy, authelia, postgres, restic, glance, gatus) lezen homelab.actief en koppelen alles automatisch.
{ config, lib, ... }:
let
  inherit (lib) mkOption mkEnableOption types;
  cfg = config.homelab;

  dienst = types.submodule ({ name, ... }: {
    options = {
      enable = mkOption { type = types.bool; default = true; description = "Dienst ${name} aan."; };
      sub = mkOption { type = types.str; default = name; description = "Subdomein: <sub>.<domein>."; };
      aliassen = mkOption {
        type = types.listOf types.str;
        default = [ ];
        description = "Extra subdomeinen voor dezelfde dienst; \"@\" = het kale domein.";
      };
      poort = mkOption { type = types.port; description = "Lokale poort (127.0.0.1) waar Caddy naartoe proxyt."; };
      upstream = mkOption {
        type = types.str;
        default = "127.0.0.1";
        description = "Adres achter Caddy (bv. een Incus-bridge-IP).";
      };
      auth = mkOption {
        type = types.enum [ "oidc" "forward" "geen" ];
        default = "forward";
        description = "oidc = dienst logt zelf in via Authelia; forward = Caddy vraagt Authelia; geen = open.";
      };
      alleenCaddy = mkOption {
        type = types.bool;
        default = false;
        description = "Poort op loopback alleen bereikbaar voor Caddy (+ statuschecks), voor diensten zonder eigen login of die Remote-User vertrouwen.";
      };
      caddyExtra = mkOption {
        type = types.lines;
        default = "";
        description = "Extra Caddy-regels bovenaan de vhost, vóór de login (bv. .well-known).";
      };
      forwardPaden = mkOption {
        type = types.listOf types.str;
        default = [ ];
        example = [ "/admin*" ];
        description = "Alleen bij auth = forward: leeg = hele host achter de login, anders alleen deze paden.";
      };
      groep = mkOption { type = types.str; default = "homelab_users"; description = "LLDAP-groep met toegang."; };
      oidc.redirectPaden = mkOption {
        type = types.listOf types.str;
        default = [ ];
        description = "OIDC-callbackpaden, bv. /user/oauth2/authelia/callback.";
      };
      oidc.publiek = mkOption {
        type = types.bool;
        default = false;
        description = "Publieke OIDC-client (PKCE, geen secret), bv. Incus.";
      };
      upstreamTls = mkOption {
        type = types.bool;
        default = false;
        description = "Upstream spreekt zelf TLS (eigen cert, bv. Incus); alleen voor loopback/bridge-adressen.";
      };
      oidc.authMethode = mkOption {
        type = types.enum [ "client_secret_basic" "client_secret_post" ];
        default = "client_secret_basic";
        description = "Hoe de dienst zijn client-secret aan Authelia geeft (token_endpoint_auth_method).";
      };
      db = mkOption { type = types.bool; default = false; description = "Eigen PostgreSQL-database + rol."; };
      paden = mkOption { type = types.listOf types.str; default = [ ]; description = "Mappen voor de back-up."; };
      lanPoorten = mkOption { type = types.listOf types.port; default = [ ]; description = "Extra TCP-poorten open op LAN."; };
      lanUdpPoorten = mkOption { type = types.listOf types.port; default = [ ]; description = "Extra UDP-poorten open op LAN."; };
      tegel = {
        titel = mkOption { type = types.str; default = name; };
        icoon = mkOption { type = types.str; default = "si:nixos"; };
      };
    };
  });

  host = sub: if sub == "@" then cfg.domein else "${sub}.${cfg.domein}";
  # Elke actieve dienst krijgt een berekend veld `hosts`: eerst <sub>.<domein>, dan de aliassen.
  actief = lib.mapAttrs (_: d: d // { hosts = map host ([ d.sub ] ++ d.aliassen); })
    (lib.filterAttrs (_: d: d.enable) cfg.diensten);
  lijst = lib.mapAttrsToList (naam: d: d // { inherit naam; }) actief;

  # Paren van verschillende diensten die op een veld botsen.
  botsingen = veld: lib.concatMap (a:
    map (b: { inherit a b; }) (builtins.filter (b: a.naam < b.naam && a.${veld} == b.${veld}) lijst)) lijst;
in
{
  options.homelab = {
    enable = mkEnableOption "de homelab-basislaag";
    domein = mkOption {
      type = types.str;
      default = "lab.barfu.nl";
      description = "Basisdomein; alle diensten worden <sub>.<domein>.";
    };
    tls = {
      modus = mkOption {
        type = types.enum [ "achter-proxy" "acme-dns" ];
        default = "achter-proxy";
        description = "achter-proxy: TLS op de publieke gateway, hier HTTP. acme-dns: eigen wildcard-certificaat.";
      };
      gatewayIp = mkOption {
        type = types.str;
        default = "10.10.20.10";  # projecten-check: ok (bewuste config, zie CLAUDE.md)
        description = "Enige adres waarvan X-Forwarded-* vertrouwd wordt (achter-proxy).";
      };
    };
    standaardDiensten = mkOption {
      type = types.bool;
      default = true;
      description = "Standaardwaarde van enable voor alle diensten in ./diensten (per dienst te overschrijven).";
    };
    auth.beleid = mkOption {
      type = types.enum [ "one_factor" "two_factor" ];
      default = "two_factor";
      description = "Authelia-niveau voor alle diensten: one_factor = alleen wachtwoord, two_factor = ook TOTP/WebAuthn.";
    };
    mail = {
      enable = mkEnableOption "uitgaande mail (SMTP) voor Authelia en diensten";
      host = mkOption { type = types.str; default = ""; };
      aliassen = mkOption {
        type = types.listOf types.str;
        default = [ ];
        description = "Extra subdomeinen voor dezelfde dienst; \"@\" = het kale domein.";
      };
      poort = mkOption { type = types.port; default = 587; };
      van = mkOption { type = types.str; default = "noreply@${cfg.domein}"; };
    };
    backup.repository = mkOption { type = types.str; default = "/var/backup/restic"; };

    diensten = mkOption { type = types.attrsOf dienst; default = { }; };

    actief = mkOption { type = types.attrsOf types.unspecified; readOnly = true; description = "Alleen aangezette diensten."; };
    export.subdomeinen = mkOption { type = types.listOf types.str; readOnly = true; };
  };

  config = {
    homelab.actief = actief;
    homelab.export.subdomeinen = lib.concatMap (d: d.hosts) lijst;

    assertions =
      map (p: { assertion = false; message = "homelab: diensten ${p.a.naam} en ${p.b.naam} gebruiken allebei subdomein '${p.a.sub}'."; }) (botsingen "sub")
      ++ map (p: { assertion = false; message = "homelab: diensten ${p.a.naam} en ${p.b.naam} gebruiken allebei poort ${toString p.a.poort}."; })
        (builtins.filter (p: p.a.upstream == p.b.upstream) (botsingen "poort"))
      # Fail closed: beschermde paden zonder forward-auth zouden stil open staan.
      ++ map (d: { assertion = d.forwardPaden == [ ] || d.auth == "forward";
                   message = "homelab: dienst ${d.naam} heeft forwardPaden maar auth = ${d.auth}; zet auth = \"forward\"."; }) lijst;
  };
}
