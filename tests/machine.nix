# Hulp voor tests: evalueer een minimale NixOS-machine met de homelab-module (container, geen bootloader).
{ lib, homelabModule }:
cfg: (lib.nixosSystem {
  system = "x86_64-linux";
  modules = [
    homelabModule
    { boot.isContainer = true; system.stateVersion = "26.05"; }
    cfg
  ];
}).config
