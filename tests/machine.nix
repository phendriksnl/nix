# Hulp voor tests: evalueer een minimale NixOS-machine met de homelab-module (container, geen bootloader).
{ lib, homelabModule, sopsModule }:
cfg: (lib.nixosSystem {
  system = "x86_64-linux";
  modules = [
    homelabModule
    sopsModule
    {
      boot.isContainer = true;
      system.stateVersion = "26.05";
      sops.defaultSopsFile = "/dev/null";
      sops.validateSopsFiles = false;
    }
    cfg
  ];
}).config
