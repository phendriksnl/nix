# Alle homelab-unit-tests; lege lijst = alles goed.
{ lib, homelabModule, sopsModule }:
let machine = import ./machine.nix { inherit lib homelabModule sopsModule; };
in
import ./opties.nix { inherit lib; }
++ import ./caddy.nix { inherit lib machine; }
++ import ./authelia.nix { inherit lib machine; }
++ import ./basis.nix { inherit lib machine; }
++ import ./diensten.nix { inherit lib machine; }
