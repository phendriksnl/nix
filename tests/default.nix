# Alle homelab-unit-tests; lege lijst = alles goed.
{ lib, homelabModule }:
let machine = import ./machine.nix { inherit lib homelabModule; };
in
import ./opties.nix { inherit lib; }
++ import ./caddy.nix { inherit lib machine; }
