# Unit-tests voor de homelab-optieboom (lib.runTests): lege lijst = alles goed.
{ lib }:
let
  # Minimale NixOS-omgeving: alleen `assertions` + onze opties.
  evalueer = cfg: (lib.evalModules {
    modules = [
      { options.assertions = lib.mkOption { type = lib.types.listOf lib.types.unspecified; default = [ ]; }; }
      ../nixos/homelab/opties.nix
      cfg
    ];
  }).config;

  mislukt = cfg: map (a: a.message) (builtins.filter (a: !a.assertion) (evalueer cfg).assertions);

  twee = a: b: {
    homelab.enable = true;
    homelab.domein = "x.nl";
    homelab.diensten = { een = a; twee = b; };
  };
in
lib.runTests {
  testZelfdeSubGeeftFout = {
    expr = builtins.any (m: lib.hasInfix "een" m && lib.hasInfix "twee" m && lib.hasInfix "git" m)
      (mislukt (twee { sub = "git"; poort = 1001; } { sub = "git"; poort = 1002; }));
    expected = true;
  };
  testZelfdePoortGeeftFout = {
    expr = builtins.any (m: lib.hasInfix "een" m && lib.hasInfix "twee" m && lib.hasInfix "1001" m)
      (mislukt (twee { sub = "a"; poort = 1001; } { sub = "b"; poort = 1001; }));
    expected = true;
  };
  testUitgezetteDienstBotstNiet = {
    expr = mislukt (twee { sub = "git"; poort = 1001; } { enable = false; sub = "git"; poort = 1001; });
    expected = [ ];
  };
  testExportSubdomeinen = {
    expr = (evalueer {
      homelab.domein = "x.nl";
      homelab.diensten.git = { sub = "git"; poort = 3000; };
      homelab.diensten.uit = { enable = false; sub = "uit"; poort = 3001; };
    }).homelab.export.subdomeinen;
    expected = [ "git.x.nl" ];
  };
  testStandaardDomein = {
    expr = (evalueer { }).homelab.domein;
    expected = "lab.barfu.nl";
  };
  testActiefAlleenAan = {
    expr = builtins.attrNames (evalueer {
      homelab.diensten.a = { sub = "a"; poort = 1; };
      homelab.diensten.b = { enable = false; sub = "b"; poort = 2; };
    }).homelab.actief;
    expected = [ "a" ];
  };
  testForwardPadenZonderForwardFaalt = {
    expr = builtins.any (m: lib.hasInfix "forwardPaden" m)
      (mislukt (twee { sub = "a"; poort = 1001; auth = "geen"; forwardPaden = [ "/admin*" ]; } { sub = "b"; poort = 1002; }));
    expected = true;
  };
}
