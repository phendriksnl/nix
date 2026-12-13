# Voordeur: één Caddy-vhost per actieve dienst, <sub>.<domein>.
# achter-proxy: HTTP op poort 80, TLS op de publieke gateway; alleen die gateway mag X-Forwarded-* zetten.
# acme-dns:     eigen certificaten via DNS-01 (token uit sops: caddy/dns-token), poort 443.
{ config, lib, ... }:
let
  cfg = config.homelab;
  achterProxy = cfg.tls.modus == "achter-proxy";
  alleenCaddy = builtins.filter (d: d.alleenCaddy) (builtins.attrValues cfg.actief);
  naam = d: lib.concatMapStringsSep ", " (h: if achterProxy then "http://${h}" else h) d.hosts;

  forwardAuth = matcher: ''
    forward_auth ${matcher}127.0.0.1:9091 {
      uri /api/authz/forward-auth
      # Altijd de echte host/uri meegeven: nooit wat de client (via de vertrouwde gateway) meestuurt.
      header_up X-Forwarded-Host {host}
      header_up X-Forwarded-Uri {uri}
      header_up X-Forwarded-Proto https
      copy_headers Remote-User Remote-Groups Remote-Email Remote-Name
    }
  '';
in
{
  config = lib.mkIf cfg.enable {
    services.caddy = {
      enable = true;
      # Admin-API alleen via een socket van Caddy zelf: op TCP (localhost:2019) kan elk lokaal proces Caddy
      # herconfigureren en zo forward-auth en alleenCaddy omzeilen. `caddy reload` leest het adres uit de config.
      globalConfig = ''
        admin unix//run/caddy/admin.sock|0600
      '' + lib.optionalString achterProxy ''
        auto_https off
        servers {
          trusted_proxies static ${cfg.tls.gatewayIp}
        }
      '';
      virtualHosts = lib.mapAttrs' (_: d: lib.nameValuePair (naam d) {
        # Identiteitsheaders van de client altijd weg (ook _-varianten: WSGI/CGI leest die als REMOTE_USER); alleen forward_auth zet ze (na inloggen) opnieuw.
        extraConfig = ''
          request_header -Remote-User
          request_header -Remote-Groups
          request_header -Remote-Email
          request_header -Remote-Name
          request_header -Remote_User
          request_header -Remote_Groups
          request_header -Remote_Email
          request_header -Remote_Name
        '' + lib.optionalString (d.caddyExtra != "") (lib.removeSuffix "\n" d.caddyExtra + "\n")
          # Login + proxy in een catch-all handle: Caddy sorteert forward_auth anders vóór de handle-paden
          # uit caddyExtra (bv. .well-known), die dan ook achter de login zouden vallen.
          + "handle {\n"
          + lib.optionalString (d.auth == "forward") (
            if d.forwardPaden == [ ] then forwardAuth ""
            else "@login path ${lib.concatStringsSep " " d.forwardPaden}\n" + forwardAuth "@login ")
          + ''
          reverse_proxy ${d.upstream}:${toString d.poort}
          }
        '';
      }) cfg.actief;
    };

    # alleenCaddy: andere processen op de VM mogen deze poorten op loopback niet bereiken; alleen gebruiker caddy
    # (vast, dus ook na herstart/reboot geldig). Eigen keten, zodat herladen van de firewall geen dubbele regels geeft.
    networking.firewall.extraCommands = lib.mkIf (alleenCaddy != [ ]) (''
      iptables -N homelab-lo 2>/dev/null || true
      iptables -F homelab-lo
      iptables -C OUTPUT -o lo -j homelab-lo 2>/dev/null || iptables -A OUTPUT -o lo -j homelab-lo
    '' + lib.concatMapStrings (d: let p = toString d.poort; in ''
      iptables -A homelab-lo -p tcp --dport ${p} -m owner --uid-owner caddy -j RETURN
      iptables -A homelab-lo -p tcp --dport ${p} -j REJECT --reject-with tcp-reset
    '') alleenCaddy);
    networking.firewall.extraStopCommands = lib.mkIf (alleenCaddy != [ ]) ''
      iptables -D OUTPUT -o lo -j homelab-lo 2>/dev/null || true
      iptables -F homelab-lo 2>/dev/null || true
      iptables -X homelab-lo 2>/dev/null || true
    '';

    # Map voor de admin-socket (zie globalConfig); systemd maakt hem bij elke start.
    systemd.services.caddy.serviceConfig.RuntimeDirectory = "caddy";

    networking.firewall.allowedTCPPorts = (if achterProxy then [ 80 ] else [ 80 443 ])
      ++ lib.concatMap (d: d.lanPoorten) (builtins.attrValues cfg.actief);
    networking.firewall.allowedUDPPorts = lib.concatMap (d: d.lanUdpPoorten) (builtins.attrValues cfg.actief);
  };
}
