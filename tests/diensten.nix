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
  testForgejoRunner = {
    expr = c.services.gitea-actions-runner.instances.homelab.url;
    expected = "http://127.0.0.1:3000";
  };
}
