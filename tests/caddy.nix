{ lib, machine }:
let
  basis = extra: lib.recursiveUpdate {
    homelab.enable = true;
    homelab.domein = "test.nl";
    homelab.standaardDiensten = false;
    homelab.diensten.git = { sub = "git"; poort = 3000; auth = "oidc"; };
    homelab.diensten.notities = { sub = "notities"; poort = 3001; auth = "forward"; };
    homelab.diensten.uit = { enable = false; sub = "uit"; poort = 3002; };
  } extra;
  hosts = cfg: builtins.attrNames (machine (basis cfg)).services.caddy.virtualHosts;
  vhost = cfg: naam: (machine (basis cfg)).services.caddy.virtualHosts.${naam};
in
lib.runTests {
  testVhostVolgtDomein = {
    expr = builtins.elem "http://git.test.nl" (hosts { });
    expected = true;
  };
  testGeenStandaardDomeinMeer = {
    expr = builtins.filter (h: lib.hasInfix "lab.barfu.nl" h) (hosts { });
    expected = [ ];
  };
  testUitgezetteDienstGeenVhost = {
    expr = builtins.filter (h: lib.hasInfix "uit." h) (hosts { });
    expected = [ ];
  };
  testAchterProxyVertrouwtAlleenGateway = {
    expr = lib.hasInfix "trusted_proxies static 10.9.9.9"
      (machine (basis { homelab.tls.gatewayIp = "10.9.9.9"; })).services.caddy.globalConfig;
    expected = true;
  };
  testForwardAuthOpForwardDienst = {
    expr = lib.hasInfix "forward_auth" (vhost { } "http://notities.test.nl").extraConfig;
    expected = true;
  };
  # Gateway is vertrouwd; X-Forwarded-Host van de client mag niet bepalen welke Authelia-regel geldt.
  testForwardAuthZetHostZelf = {
    expr = lib.hasInfix "header_up X-Forwarded-Host {host}" (vhost { } "http://notities.test.nl").extraConfig;
    expected = true;
  };
  testGeenForwardAuthOpOidcDienst = {
    expr = lib.hasInfix "forward_auth" (vhost { } "http://git.test.nl").extraConfig;
    expected = false;
  };
  testLanPoortenOpen = {
    expr = builtins.elem 2222 (machine (basis { homelab.diensten.git.lanPoorten = [ 2222 ]; })).networking.firewall.allowedTCPPorts;
    expected = true;
  };
  testLanPoortenUitgezetteDienstDicht = {
    expr = builtins.elem 2223 (machine (basis { homelab.diensten.uit.lanPoorten = [ 2223 ]; })).networking.firewall.allowedTCPPorts;
    expected = false;
  };
  testAcmeDnsZonderHttpPrefix = {
    expr = builtins.elem "git.test.nl" (hosts { homelab.tls.modus = "acme-dns"; });
    expected = true;
  };
  # Aliassen: "@" = het kale domein; zelfde vhost, zelfde login.
  testAliasInZelfdeVhost = {
    expr = builtins.elem "http://notities.test.nl, http://test.nl, http://n.test.nl"
      (hosts { homelab.diensten.notities.aliassen = [ "@" "n" ]; homelab.diensten.start.aliassen = lib.mkForce [ ]; });
    expected = true;
  };
  testAliasInExport = {
    expr = builtins.elem "n.test.nl"
      (machine (basis { homelab.diensten.notities.aliassen = [ "n" ]; })).homelab.export.subdomeinen;
    expected = true;
  };
  testVerzamelsiteOpKaalDomein = {
    expr = builtins.filter (h: lib.hasInfix "start.test.nl" h) (hosts { });
    expected = [ "http://start.test.nl, http://test.nl, http://dashboard.test.nl" ];
  };
  testLldapSub = {
    expr = builtins.any (lib.hasInfix "http://lldap.test.nl") (hosts { });
    expected = true;
  };
  testCaddyExtraVoorAuth = {
    expr = let t = (vhost { homelab.diensten.notities.caddyExtra = "header X-Proef ja"; } "http://notities.test.nl").extraConfig;
               idx = sub: builtins.stringLength (builtins.head (lib.splitString sub t)); in
      idx "header X-Proef ja" < idx "forward_auth";
    expected = true;
  };
  testForwardPadenAlleenPad = {
    expr = let t = (vhost { homelab.diensten.notities.forwardPaden = [ "/admin*" ]; } "http://notities.test.nl").extraConfig; in
      lib.hasInfix "@login path /admin*" t && lib.hasInfix "forward_auth @login" t;
    expected = true;
  };
  # Client mag zich nooit als iemand anders voordoen: identiteitsheaders altijd eerst weg.
  testIdentiteitsheadersGestript = {
    expr = lib.hasInfix "request_header -Remote-User" (vhost { homelab.diensten.notities.forwardPaden = [ "/admin*" ]; } "http://notities.test.nl").extraConfig
      && lib.hasInfix "request_header -Remote-User" (vhost { } "http://git.test.nl").extraConfig
      # WSGI/CGI maakt van Remote_User ook REMOTE_USER.
      && lib.hasInfix "request_header -Remote_User" (vhost { } "http://git.test.nl").extraConfig;
    expected = true;
  };
  # Caddy sorteert forward_auth vóór handle; login + proxy moeten dus zelf in een (catch-all) handle staan,
  # zodat handle-paden uit caddyExtra (bv. .well-known) zonder login werken.
  testLoginInCatchAllHandle = {
    expr = builtins.match ".*handle \\{[^}]*forward_auth.*reverse_proxy.*" (vhost { } "http://notities.test.nl").extraConfig != null;
    expected = true;
  };
}
