# Tests per dienstmodule (nixos/homelab/diensten/*): config volgt het domein, en uitzetten zet de dienst echt uit.
{ lib, machine }:
let
  basis = extra: machine (lib.recursiveUpdate {
    homelab.enable = true;
    homelab.domein = "test.nl";
  } extra);
  c = basis { };
  uit = naam: basis { homelab.diensten.${naam}.enable = false; };
  vhost = m: naam: m.services.caddy.virtualHosts.${naam}.extraConfig;
  monitorSites = m: (builtins.head (builtins.filter (w: w.type == "monitor")
    (lib.concatMap (k: k.widgets) (builtins.head m.services.glance.settings.pages).columns))).sites;
  client = m: id: builtins.head (builtins.filter (x: x.client_id == id)
    m.services.authelia.instances.main.settings.identity_providers.oidc.clients);
in
lib.runTests {
  testForgejoRootUrl = {
    expr = c.services.forgejo.settings.server.ROOT_URL;
    expected = "https://git.test.nl/";
  };
  testForgejoOidcRedirect = {
    expr = (client c "forgejo").redirect_uris;
    expected = [ "https://git.test.nl/user/oauth2/authelia/callback" ];
  };
  testForgejoUitIsUit = {
    expr = (uit "forgejo").services.forgejo.enable;
    expected = false;
  };
  testForgejoSshLan = {
    expr = builtins.elem 2222 c.networking.firewall.allowedTCPPorts;
    expected = true;
  };
  # Workflows in een container, nooit direct op de host (toegang tot lokale diensten).
  testForgejoRunnerGeenHost = {
    expr = builtins.any (lib.hasSuffix ":host") c.services.gitea-actions-runner.instances.homelab.labels;
    expected = false;
  };
  testForgejoGeenAutoKoppeling = { expr = c.services.forgejo.settings.oauth2_client.ACCOUNT_LINKING; expected = "login"; };
  testForgejoRunner = {
    expr = c.services.gitea-actions-runner.instances.homelab.url;
    expected = "https://git.test.nl";
  };
  testMinifluxOidcRedirect = {
    expr = (client c "miniflux").redirect_uris;
    expected = [ "https://rss.test.nl/oauth2/oidc/callback" ];
  };
  testMinifluxGeenLokaleLogin = {
    expr = c.services.miniflux.config.DISABLE_LOCAL_AUTH;
    expected = 1;
  };
  testMinifluxUitIsUit = { expr = (uit "miniflux").services.miniflux.enable; expected = false; };
  testReadeckPoort = { expr = c.services.readeck.settings.server.port; expected = 8084; };
  testReadeckUitIsUit = { expr = (uit "readeck").services.readeck.enable; expected = false; };
  testVaultwardenRegistratieDicht = { expr = c.services.vaultwarden.config.SIGNUPS_ALLOWED; expected = false; };
  testVaultwardenAdminAchterLogin = {
    expr = let t = vhost c "http://kluis.test.nl"; in
      lib.hasInfix "@login path /admin*" t && lib.hasInfix "forward_auth @login" t;
    expected = true;
  };
  testVaultwardenUitIsUit = { expr = (uit "vaultwarden").services.vaultwarden.enable; expected = false; };
  testCalibreHeaderLogin = {
    expr = c.services.calibre-web.options.reverseProxyAuth;
    expected = { enable = true; header = "Remote-User"; };
  };
  testCalibreUitIsUit = { expr = (uit "calibre-web").services.calibre-web.enable; expected = false; };
  testTheloungePrive = { expr = c.services.thelounge.public; expected = false; };
  testTheloungeUitIsUit = { expr = (uit "thelounge").services.thelounge.enable; expected = false; };
  testPaperlessOidcRedirect = {
    expr = (client c "paperless").redirect_uris;
    expected = [ "https://papier.test.nl/accounts/oidc/authelia/login/callback/" ];
  };
  testPaperlessPost = { expr = (client c "paperless").token_endpoint_auth_method; expected = "client_secret_post"; };
  testPaperlessWebHeeftNetwerk = { expr = c.systemd.services.paperless-web.serviceConfig.PrivateNetwork; expected = false; };
  testPaperlessUitIsUit = { expr = (uit "paperless").services.paperless.enable; expected = false; };
  testBookstackOidcRedirect = {
    expr = (client c "bookstack").redirect_uris;
    expected = [ "https://wiki.test.nl/oidc/callback" ];
  };
  testBookstackZonderNginx = { expr = c.services.nginx.enable; expected = false; };
  testBookstackLokaal = {
    expr = lib.hasInfix "bind 127.0.0.1" (c.services.caddy.virtualHosts.":8082".extraConfig or "");
    expected = true;
  };
  testMysqlDumpInBackup = {
    expr = builtins.elem "/var/backup/mysql" c.services.restic.backups.homelab.paths;
    expected = true;
  };
  testBookstackUitIsUit = { expr = (uit "bookstack").services.bookstack.enable; expected = false; };
  # Job-containers krijgen nooit de podman-socket of privileged-modus (anders root op de host).
  testRunnerGeenSocketInJobs = {
    expr = c.services.gitea-actions-runner.instances.homelab.settings.container;
    expected = { docker_host = "-"; privileged = false; valid_volumes = [ ]; };
  };
  testVaultwardenEchtIp = {
    expr = c.services.vaultwarden.config.IP_HEADER == "X-Real-IP"
      && lib.hasInfix "request_header X-Real-IP {client_ip}" (vhost c "http://kluis.test.nl");
    expected = true;
  };
  testTheloungeGeenPrefetch = { expr = c.services.thelounge.extraConfig.prefetch; expected = false; };
  testTuwunelServerNaamIsDomein = { expr = c.services.matrix-tuwunel.settings.global.server_name; expected = "test.nl"; };
  testTuwunelGeenFederatie = { expr = c.services.matrix-tuwunel.settings.global.allow_federation; expected = false; };
  testWellKnownOpKaalDomein = {
    expr = let t = vhost c "http://start.test.nl, http://test.nl, http://dashboard.test.nl"; in
      lib.hasInfix "/.well-known/matrix/client" t && lib.hasInfix "https://matrix.test.nl" t;
    expected = true;
  };
  testElementWijstNaarMatrix = {
    expr = let t = c.services.caddy.virtualHosts.":8981".extraConfig or ""; in
      lib.hasInfix "element-web" t && lib.hasInfix "file_server" t;
    expected = true;
  };
  testTuwunelUitIsUit = { expr = (uit "tuwunel").services.matrix-tuwunel.enable; expected = false; };
  testElementUitGeenVhost = { expr = (uit "element").services.caddy.virtualHosts ? ":8981"; expected = false; };
  testMediamtxLanPoorten = {
    expr = builtins.all (p: builtins.elem p c.networking.firewall.allowedTCPPorts) [ 8554 1935 8889 ]
      && builtins.elem 8189 c.networking.firewall.allowedUDPPorts;
    expected = true;
  };
  testMediamtxHlsLokaal = { expr = c.services.mediamtx.settings.hlsAddress; expected = "127.0.0.1:8888"; };
  testMediamtxApiUit = { expr = c.services.mediamtx.settings.api; expected = false; };
  testMediamtxUitIsUit = { expr = (uit "mediamtx").services.mediamtx.enable; expected = false; };
  testOpenWebuiPraatMetLitellm = { expr = c.services.open-webui.environment.OPENAI_API_BASE_URL; expected = "http://127.0.0.1:4000/v1"; };
  testOpenWebuiOidcRedirect = {
    expr = (client c "open-webui").redirect_uris;
    expected = [ "https://ai.test.nl/oauth/oidc/callback" ];
  };
  testOpenWebuiGeenLoginFormulier = { expr = c.services.open-webui.environment.ENABLE_LOGIN_FORM; expected = "False"; };
  testLitellmUiAchterLogin = {
    expr = let t = vhost c "http://llm.test.nl"; in lib.hasInfix "@login path /ui*" t && lib.hasInfix "forward_auth @login" t;
    expected = true;
  };
  testLitellmLokaal = { expr = c.services.litellm.host; expected = "127.0.0.1"; };
  testLitellmUitIsUit = { expr = (uit "litellm").services.litellm.enable; expected = false; };
  testOpenWebuiUitIsUit = { expr = (uit "open-webui").services.open-webui.enable; expected = false; };
  # Publiceren alleen met wachtwoord; anoniem (LAN) mag alleen kijken.
  testMediamtxPubliecerenMetWachtwoord = {
    expr = map (u: u.user) (builtins.filter (u: builtins.elem { action = "publish"; } u.permissions)
      c.services.mediamtx.settings.authInternalUsers);
    expected = [ "publiceer" ];
  };
  testMediamtxWachtwoordUitSops = {
    expr = builtins.length c.systemd.services.mediamtx.serviceConfig.EnvironmentFile;
    expected = 1;
  };
  testCodeAlleenAdmins = {
    expr = [ c.homelab.actief.opencode.groep c.homelab.actief.code-server.groep ];
    expected = [ "homelab_admins" "homelab_admins" ];
  };
  testCodeServerZonderEigenWachtwoord = { expr = c.services.code-server.auth; expected = "none"; };
  testCodeServerAlsOntwikkel = { expr = c.services.code-server.user; expected = "ontwikkel"; };
  testOpencodeLokaal = {
    expr = lib.hasInfix "--hostname 127.0.0.1 --port 4096" c.systemd.services.opencode.serviceConfig.ExecStart;
    expected = true;
  };
  testOntwikkelKrijgtPakketten = {
    expr = builtins.elem "caddy" (map lib.getName (basis { homelab.ontwikkel.pakketten = [ c.services.caddy.package ]; }).users.users.ontwikkel.packages);
    expected = true;
  };
  testAtticLokaal = { expr = c.services.atticd.settings.listen; expected = "127.0.0.1:8086"; };
  testAtticUitIsUit = { expr = (uit "attic").services.atticd.enable; expected = false; };
  # Diensten zonder eigen login (code-server, opencode) en die Remote-User vertrouwen (Calibre-Web):
  # op loopback alleen bereikbaar voor Caddy (en de statuschecks), niet voor andere processen op de VM.
  testNftables = { expr = c.networking.nftables.enable; expected = true; };
  testAlleenCaddyNft = {
    expr = let t = c.networking.nftables.tables.homelab-lo.content; in
      builtins.all (p: lib.hasInfix "tcp dport ${toString p} meta skuid != ${toString c.users.users.caddy.uid} reject with tcp reset" t) [ 4096 4444 8083 ];
    expected = true;
  };
  testAlleenCaddyNietVoorRest = {
    expr = lib.hasInfix "dport 3000 " c.networking.nftables.tables.homelab-lo.content;
    expected = false;
  };
  testGatusViaPubliekeUrlVoorAlleenCaddy = {
    expr = (builtins.head (builtins.filter (e: e.name == "IDE") c.services.gatus.settings.endpoints)).url;
    expected = "https://ide.test.nl";
  };
  # Eindreview: DynamicUser-diensten hebben hun data in /var/lib/private (/var/lib/<x> is een symlink).
  testBackupEchteDataTuwunelAttic = {
    expr = builtins.all (p: builtins.elem p c.services.restic.backups.homelab.paths) [ "/var/lib/private/tuwunel" "/var/lib/private/atticd" ];
    expected = true;
  };
  # Eindreview: Caddy-admin-API niet op TCP (anders kan elk lokaal proces Caddy herconfigureren).
  testCaddyAdminAlleenSocket = {
    expr = lib.hasInfix "admin unix//run/caddy/admin.sock" c.services.caddy.globalConfig;
    expected = true;
  };
  testBookstackAfbeeldingenViaPhp = { expr = c.services.bookstack.settings.STORAGE_TYPE; expected = "local_secure"; };
  testBookstackRollenKoppeling = {
    expr = builtins.elem "bookstack-setup.service" c.systemd.services.bookstack-rollen.after;
    expected = true;
  };
  testCalibreBibliotheekSchrijfbaar = {
    expr = builtins.elem "/var/lib/calibre-bibliotheek" c.systemd.services.calibre-web.serviceConfig.ReadWritePaths;
    expected = true;
  };
  testModuleUitEvalueert = {
    expr = let m = machine { homelab.enable = false; }; in builtins.all (a: a.assertion) m.assertions;
    expected = true;
  };
  testCaddySocketMapBestaat = { expr = c.systemd.services.caddy.serviceConfig.RuntimeDirectory; expected = "caddy"; };
  testIncusAlleenLokaal = { expr = c.virtualisation.incus.preseed.config."core.https_address"; expected = "127.0.0.1:8443"; };
  testIncusOidcRedirect = {
    expr = (client c "incus").redirect_uris;
    expected = [ "https://incus.test.nl/oidc/callback" ];
  };
  testIncusPubliekeClient = {
    expr = let k = client c "incus"; in [ k.public k.token_endpoint_auth_method (k ? client_secret) ];
    expected = [ true "none" false ];
  };
  testIncusAlleenAdmins = {
    expr = c.services.authelia.instances.main.settings.identity_providers.oidc.authorization_policies.incus.rules;
    expected = [{ policy = c.homelab.auth.beleid; subject = "group:homelab_admins"; }];
  };
  testUpstreamTls = {
    # Host doorgeven: Caddy zet hem bij TLS-upstreams anders op het upstream-adres (Incus bouwt er de callback-URL mee).
    expr = let t = vhost c "http://incus.test.nl"; in lib.hasInfix "reverse_proxy https://127.0.0.1:8443" t && lib.hasInfix "tls_insecure_skip_verify" t
      && lib.hasInfix "header_up Host {host}" t;
    expected = true;
  };
  # Bridge niet "trusted": gasten (HAOS) krijgen alleen DNS/DHCP van de host.
  testIncusBridgeNietVertrouwd = { expr = builtins.elem "incusbr0" c.networking.firewall.trustedInterfaces; expected = false; };
  testIncusBridgeAlleenDnsDhcp = {
    expr = with c.networking.firewall.interfaces.incusbr0; [ allowedUDPPorts allowedTCPPorts ];
    expected = [ [ 53 67 ] [ 53 2049 ] ];
  };
  testIncusAudience = {
    expr = let k = client c "incus"; in [ c.virtualisation.incus.preseed.config."oidc.audience" k.audience k.access_token_signed_response_alg ];
    expected = [ "incus" [ "incus" ] "RS256" ];
  };
  testMediamtxAnoniemAlleenLan = {
    expr = (builtins.elemAt c.services.mediamtx.settings.authInternalUsers 1).ips;
    expected = [ "10.10.0.0/16" "127.0.0.1/32" ];  # projecten-check: ok (bewuste config, zie CLAUDE.md)
  };
  testHaUpstream = { expr = with c.homelab.actief.ha; [ upstream poort auth ]; expected = [ "10.200.0.10" 80 "geen" ]; };
  testHaosVersieVast = {
    expr = lib.hasInfix "haos_ova-18.4.qcow2.xz" c.systemd.services.haos-inrichten.script;
    expected = true;
  };
  # Pas klaar met een vlagbestand aan het eind: een half aangemaakte VM wordt opnieuw gemaakt, een complete nooit.
  testHaosIdempotent = {
    expr = let t = c.systemd.services.haos-inrichten.script; in
      lib.hasInfix "[ -e /var/lib/incus/haos-ingericht ] && exit 0" t && lib.hasSuffix "touch /var/lib/incus/haos-ingericht\n" t;
    expected = true;
  };
  testHaosNaIncus = { expr = builtins.elem "incus-preseed.service" c.systemd.services.haos-inrichten.after; expected = true; };
  testHaUitIsUit = { expr = (uit "ha").systemd.services ? haos-inrichten; expected = false; };
  # Eindreview plan 4 #1: de HAOS-VM alleen voor Caddy (niet voor runner-jobs/lokale processen).
  testBridgeGeenNieuweForward = {
    expr = lib.hasInfix "oifname \"incusbr0\" ct state new drop" c.networking.nftables.tables.homelab-incus.content;
    expected = true;
  };
  testHaAlleenCaddy = {
    expr = lib.hasInfix "ip daddr 10.200.0.10 ct state new meta skuid != ${toString c.users.users.caddy.uid} reject" c.networking.nftables.tables.homelab-lo.content;
    expected = true;
  };
  # #2: HA-back-ups naar een NFS-share op de host, die restic meeneemt.
  testHaBackupShare = {
    expr = lib.hasInfix "/var/lib/haos-backup 10.200.0.10(" c.services.nfs.server.exports
      && builtins.elem "/var/lib/haos-backup" c.services.restic.backups.homelab.paths
      && builtins.elem 2049 c.networking.firewall.interfaces.incusbr0.allowedTCPPorts;
    expected = true;
  };
  # #7/#8: komma-gescheiden scopes en refresh tokens (anders elk uur opnieuw inloggen).
  testIncusRefresh = {
    expr = let k = client c "incus"; in [ c.virtualisation.incus.preseed.config."oidc.scopes" k.grant_types (builtins.elem "offline_access" k.scopes) ];
    expected = [ "openid,email,profile,groups,offline_access" [ "authorization_code" "refresh_token" ] true ];
  };
  # #9: Glance controleert TLS-upstreams via https.
  testGlanceTlsCheck = {
    expr = let s = builtins.head (builtins.filter (x: x.title == "Incus") (monitorSites c)); in [ s.check-url s.allow-insecure ];
    expected = [ "https://127.0.0.1:8443" true ];
  };
  # Gasten kunnen geen ander IP/MAC claimen (NFS-export en alleenCaddy hangen aan 10.200.0.10).
  testGastenIpFilter = {
    expr = let eth0 = (builtins.head c.virtualisation.incus.preseed.profiles).devices.eth0; in
      [ eth0."security.ipv4_filtering" eth0."security.mac_filtering" ];
    expected = [ "true" "true" ];
  };
  testHaosIpFilterAltijd = {
    expr = let t = c.systemd.services.haos-inrichten.script; in
      lib.hasPrefix "incus info haos >/dev/null 2>&1 && incus config device set haos eth0 security.ipv4_filtering=true security.mac_filtering=true" t;
    expected = true;
  };
  # HA vertrouwt alleen de bridge-host als proxy; eenmalig toegevoegd, bestaande http-config blijft staan.
  testHaosProxy = {
    expr = let t = c.systemd.services.haos-proxy.script; in
      lib.hasInfix ".data.stable.use_x_forwarded_for = true | .data.stable.trusted_proxies = [\"10.200.0.1\"]" t
      && lib.hasInfix "select(.data.stable.use_x_forwarded_for == true)" t
      && builtins.elem "haos-inrichten.service" c.systemd.services.haos-proxy.after;
    expected = true;
  };
}
