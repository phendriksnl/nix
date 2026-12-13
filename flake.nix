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

      pkgsVoor = system: import nixpkgs { inherit system config; };
      unstable-voor = system: import nixpkgs-unstable { inherit system config; };
      devPakketten = system: import ./pakketten/dev.nix {
        pkgs = pkgsVoor system;
        unstable = unstable-voor system;
      };
    in
    {
      # nix develop github:phendriksnl/nix#dev  — gebruikt alleen nixpkgs/nixpkgs-unstable,
      # geen server-inputs.
      devShells = forSystemen (system:
        let
          pkgs = pkgsVoor system;
          dev = pkgs.mkShell {
            name = "dev";
            packages = devPakketten system;
            shellHook = ''echo "dev-omgeving geladen (github:phendriksnl/nix#dev)"'';
          };
        in
        { inherit dev; default = dev; });

      # Blijvende omgeving: home-manager switch --flake github:phendriksnl/nix#deck
      homeModules.dev = import ./home/dev.nix { inherit unstable-voor; };

      homeConfigurations.deck = home-manager.lib.homeManagerConfiguration {
        pkgs = pkgsVoor "x86_64-linux";
        modules = [ self.homeModules.dev ./home/deck.nix ];
      };

      checks = forSystemen (system:
        let
          pkgs = pkgsVoor system;
          shell = self.devShells.${system}.dev;
        in
        {
          dev-shell = shell;
        } // lib.optionalAttrs (system == "x86_64-linux") {
          home-deck = self.homeConfigurations.deck.activationPackage;

          # homeModules.dev moet ook werken met kale nixpkgs (zonder onze overlay/unfree-instelling).
          home-module-los = (home-manager.lib.homeManagerConfiguration {
            pkgs = nixpkgs.legacyPackages.${system};
            modules = [
              self.homeModules.dev
              { home.username = "test"; home.homeDirectory = "/home/test"; home.stateVersion = "26.05";
                ik.naam = "Test"; ik.email = "test@example.org"; }
            ];
          }).activationPackage;

          # PATH van de bestaande opzet blijft: ~/.local/bin (ori), ~/.cargo/bin, nix-profiel in bash.
          home-pad = pkgs.runCommand "home-pad-check" { } ''
            h=${self.homeConfigurations.deck.activationPackage}/home-path/etc/profile.d/hm-session-vars.sh
            grep -q '.local/bin' $h || { echo "~/.local/bin ontbreekt in PATH"; exit 1; }
            grep -q '.cargo/bin' $h || { echo "~/.cargo/bin ontbreekt in PATH"; exit 1; }
            grep -q 'nix-profile/etc/profile.d/nix.sh' ${self.homeConfigurations.deck.activationPackage}/home-files/.bashrc \
              || { echo "nix.sh wordt niet geladen in .bashrc"; exit 1; }
            touch $out
          '';
        } // {
          # Alle tools uit de pakketlijst moeten in de shell te vinden zijn.
          dev-tools = pkgs.runCommand "dev-tools-check" { nativeBuildInputs = devPakketten system; } ''
            export HOME=$TMPDIR
            for t in rg fd gh git lazygit delta fzf bat eza zoxide jq yq btop tmux ast-grep shellcheck \
                     direnv node bun uv python3 zig go gcc tsc pyright gopls clangd \
                     opencode codex gemini aider sops age nom nvd ; do
              command -v "$t" >/dev/null || { echo "ontbreekt: $t"; exit 1; }
            done
            ${lib.optionalString (system == "x86_64-linux") ''
              for t in claude tuios esptool adb; do command -v "$t" >/dev/null || { echo "ontbreekt: $t"; exit 1; }; done
            ''}
            touch $out
          '';
        });
    };
}
