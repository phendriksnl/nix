{
  description = "Patrick: dev-omgeving (overal) en homelab-server, als één publieke flake";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    # Snel bewegende pakketten (AI-agents) komen uit unstable.
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
    home-manager.url = "github:nix-community/home-manager/release-26.05";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs = { self, nixpkgs, nixpkgs-unstable, home-manager, ... }:
    let
      lib = nixpkgs.lib;
      systemen = [ "x86_64-linux" "aarch64-linux" ];
      forSystemen = f: lib.genAttrs systemen f;

      # Unfree alleen per pakket, expliciet.
      unfreeToegestaan = [ "claude-code" ];
      config.allowUnfreePredicate = p: builtins.elem (lib.getName p) unfreeToegestaan;

      pkgsVoor = system: import nixpkgs {
        inherit system config;
        overlays = [ (_: _: { unstable = import nixpkgs-unstable { inherit system config; }; }) ];
      };
    in
    {
      checks = forSystemen (_: { });
    };
}
