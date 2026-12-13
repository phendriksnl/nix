{ lib, machine }:
let
  basis = extra: machine (lib.recursiveUpdate {
    homelab.enable = true;
    homelab.domein = "test.nl";
    homelab.standaardDiensten = false;
    homelab.diensten.git = { sub = "git"; poort = 3000; db = true; paden = [ "/var/lib/forgejo" ]; tegel.titel = "Git"; };
    homelab.diensten.uit = { enable = false; sub = "uit"; poort = 3002; db = true; paden = [ "/var/lib/uit" ]; };
  } extra);
  c = basis { };
  alleWidgets = m: lib.concatMap (k: k.widgets) (builtins.head m.services.glance.settings.pages).columns;
  monitor = m: builtins.head (builtins.filter (w: w.type == "monitor") (alleWidgets m));
in
lib.runTests {
  testDatabaseVoorDbDienst = {
    expr = builtins.elem "git" c.services.postgresql.ensureDatabases;
    expected = true;
  };
  testRolMetEigenaarschap = {
    expr = builtins.any (u: u.name == "git" && u.ensureDBOwnership) c.services.postgresql.ensureUsers;
    expected = true;
  };
  testGeenDatabaseVoorUitgezetteDienst = {
    expr = builtins.elem "uit" c.services.postgresql.ensureDatabases;
    expected = false;
  };
  testBackupPaden = {
    expr = builtins.all (p: builtins.elem p c.services.restic.backups.homelab.paths)
      [ "/var/lib/forgejo" "/var/backup/postgresql" ];
    expected = true;
  };
  testBackupNietVoorUitgezetteDienst = {
    expr = builtins.elem "/var/lib/uit" c.services.restic.backups.homelab.paths;
    expected = false;
  };
  testBackupRepositoryOptie = {
    expr = (basis { homelab.backup.repository = "/mnt/elders"; }).services.restic.backups.homelab.repository;
    expected = "/mnt/elders";
  };
  testGlanceTegelPerDienst = {
    expr = builtins.any (s: s.title == "Git" && s.url == "https://git.test.nl")
      (monitor c).sites;
    expected = true;
  };
  testProjectWidgetPerRepo = {
    expr = map (w: w.repository) (builtins.filter (w: w.type == "repository")
      (alleWidgets (basis { homelab.overzicht.projecten = [ "a/b" ]; })));
    expected = [ "a/b" ];
  };
  testLinksPerGroep = {
    expr = (builtins.head (builtins.head (builtins.filter (w: w.type == "bookmarks")
      (alleWidgets (basis { homelab.overzicht.links = [{ titel = "X"; url = "https://x"; groep = "G"; }]; })))).groups).title;
    expected = "G";
  };
  testGatusCheckPerDienst = {
    expr = builtins.any (e: e.url == "http://127.0.0.1:3000") c.services.gatus.settings.endpoints;
    expected = true;
  };
  testGatusNietVoorUitgezetteDienst = {
    expr = builtins.any (e: e.url == "http://127.0.0.1:3002") c.services.gatus.settings.endpoints;
    expected = false;
  };
  testGeenPostgresPadZonderDb = {
    expr = builtins.elem "/var/backup/postgresql"
      (basis { homelab.diensten.git.db = false; }).services.restic.backups.homelab.paths;
    expected = false;
  };
  # Caddy krijgt via reverse_proxy de originele Host; de whoami-site moet op poort matchen, niet op host.
  testWhoamiLuistertOpPoort = {
    expr = let c = basis { homelab.diensten.whoami.enable = true; }; in
      lib.hasInfix "bind 127.0.0.1" (c.services.caddy.virtualHosts.":8999".extraConfig or "");
    expected = true;
  };
  testWhoamiStandaardUit = {
    expr = c.homelab.diensten ? whoami && c.homelab.diensten.whoami.enable;
    expected = false;
  };
}
