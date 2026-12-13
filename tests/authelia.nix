{ lib, machine }:
let
  basis = extra: machine (lib.recursiveUpdate {
    homelab.enable = true;
    homelab.domein = "test.nl";
    homelab.standaardDiensten = false;
    homelab.diensten.git = {
      sub = "git"; poort = 3000; auth = "oidc"; groep = "git_mensen";
      oidc.redirectPaden = [ "/user/oauth2/authelia/callback" ];
    };
    homelab.diensten.notities = { sub = "notities"; poort = 3001; auth = "forward"; groep = "lezers"; };
    homelab.diensten.uit = { enable = false; sub = "uit"; poort = 3002; auth = "oidc"; };
  } extra);
  a = cfg: (basis cfg).services.authelia.instances.main.settings;
  clients = cfg: (a cfg).identity_providers.oidc.clients;
  client = cfg: id: builtins.head (builtins.filter (c: c.client_id == id) (clients cfg));
in
lib.runTests {
  testOidcClientRedirect = {
    expr = (client { } "git").redirect_uris;
    expected = [ "https://git.test.nl/user/oauth2/authelia/callback" ];
  };
  testOidcClientAlleenVoorOidcDiensten = {
    expr = map (c: c.client_id) (clients { });
    expected = [ "git" ];
  };
  testOidcGroepBeleid = {
    expr = (a { }).identity_providers.oidc.authorization_policies.git.rules;
    expected = [{ policy = "two_factor"; subject = "group:git_mensen"; }];
  };
  testForwardRegelMetGroep = {
    expr = builtins.any (r: r.domain == [ "notities.test.nl" ] && r.subject == [ "group:lezers" ])
      (a { }).access_control.rules;
    expected = true;
  };
  testUitgezetteDienstGeenRegel = {
    expr = builtins.any (r: builtins.elem "uit.test.nl" r.domain) (a { }).access_control.rules;
    expected = false;
  };
  testCookieDomeinIsBasisdomein = {
    expr = map (c: c.domain) (a { }).session.cookies;
    expected = [ "test.nl" ];
  };
  testAutheliaUrlVolgtDomein = {
    expr = map (c: c.authelia_url) (a { }).session.cookies;
    expected = [ "https://auth.test.nl" ];
  };
  testAutheliaBindtAlsEigenGebruiker = {
    expr = (a { }).authentication_backend.ldap.user;
    expected = "uid=authelia,ou=people,dc=test,dc=nl";
  };
  testAutheliaGebruiktNietHetAdminWachtwoord = {
    expr = (basis { }).sops.secrets."authelia/ldap".key;
    expected = "lldap/authelia";
  };
  testLldapInrichtingNaLldap = {
    expr = builtins.elem "lldap.service" (basis { }).systemd.services.lldap-inrichten.after;
    expected = true;
  };
  # Geen wachtwoorden in argv: lldap-cli (zet ze in curl/lldap_set_password-argumenten) wordt niet gebruikt.
  testLldapInrichtingZonderLldapCli = {
    expr = builtins.any (p: lib.hasInfix "lldap-cli" (toString p)) (basis { }).systemd.services.lldap-inrichten.path;
    expected = false;
  };
  testLldapInrichtingPriveWerkmap = {
    expr = (basis { }).systemd.services.lldap-inrichten.serviceConfig.RuntimeDirectoryMode;
    expected = "0700";
  };
  # Zonder OIDC-diensten moet Authelia OIDC helemaal uit hebben (anders start Authelia niet).
  testGeenOidcZonderOidcDiensten = {
    expr = let c = basis { homelab.diensten.git.auth = "forward"; }; in
      [ (c.services.authelia.instances.main.settings ? identity_providers)
        c.services.authelia.instances.main.secrets.oidcHmacSecretFile ];
    expected = [ false null ];
  };
  testWachtwoordResetUit = {
    expr = (a { }).authentication_backend.password_reset.disable;
    expected = true;
  };
  testGeheimenHerstartenDiensten = {
    expr = let c = basis { }; in
      builtins.elem "lldap.service" c.sops.secrets."lldap/admin".restartUnits
      && builtins.elem "lldap-inrichten.service" c.sops.secrets."lldap/authelia".restartUnits
      && builtins.elem "authelia-main.service" c.sops.secrets."authelia/jwt".restartUnits;
    expected = true;
  };
  testLldapHerstartBijFout = {
    expr = (basis { }).systemd.services.lldap.serviceConfig.Restart;
    expected = "on-failure";
  };
  testLldapBaseDn = {
    expr = (basis { }).services.lldap.settings.ldap_base_dn;
    expected = "dc=test,dc=nl";
  };
  testAuthEnLdapAlsDienst = {
    expr = builtins.all (h: builtins.hasAttr h (basis { }).services.caddy.virtualHosts)
      [ "http://auth.test.nl" "http://lldap.test.nl" ];
    expected = true;
  };
  testForwardRegelDektAliassen = {
    expr = builtins.head (builtins.filter (r: builtins.elem "notities.test.nl" r.domain)
      (a { homelab.diensten.notities.aliassen = [ "@" ]; }).access_control.rules);
    expected = { domain = [ "notities.test.nl" "test.nl" ]; subject = [ "group:lezers" ]; policy = "two_factor"; };
  };
  # Cookies van *.barfu.nl (oude Kanidm/oauth2-proxy-login) gaan mee naar *.lab.barfu.nl: 4 KB gaf 431.
  testGroteHeadersPassen = {
    expr = (a { }).server.buffers;
    expected = { read = 65536; write = 65536; };
  };
  testEenFactorVoorForward = {
    expr = lib.unique (map (r: r.policy) (a { homelab.auth.beleid = "one_factor"; }).access_control.rules);
    expected = [ "one_factor" ];
  };
  testEenFactorVoorOidc = {
    expr = (a { homelab.auth.beleid = "one_factor"; }).identity_providers.oidc.authorization_policies.git.rules;
    expected = [{ policy = "one_factor"; subject = "group:git_mensen"; }];
  };
  testOidcAuthMethodeStandaardBasic = {
    expr = (client { } "git").token_endpoint_auth_method;
    expected = "client_secret_basic";
  };
  testOidcAuthMethodeInstelbaar = {
    expr = (client { homelab.diensten.git.oidc.authMethode = "client_secret_post"; } "git").token_endpoint_auth_method;
    expected = "client_secret_post";
  };
}
