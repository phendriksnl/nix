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
}
