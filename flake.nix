{
  description = "Patrick: dev-omgeving (overal) en homelab-server, als één publieke flake";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    # Snel bewegende pakketten (AI-agents) komen uit unstable.
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
    home-manager.url = "github:nix-community/home-manager/release-26.05";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";
    # Alleen voor NixOS-machines; devShells en homeModules gebruiken dit nooit.
    sops-nix.url = "github:Mic92/sops-nix";
    sops-nix.inputs.nixpkgs.follows = "nixpkgs";
    disko.url = "github:nix-community/disko";
    disko.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs = { self, nixpkgs, nixpkgs-unstable, home-manager, sops-nix, disko, ... }:
    let
      lib = nixpkgs.lib;
      systemen = [ "x86_64-linux" "aarch64-linux" ];
      forSystemen = f: lib.genAttrs systemen f;

      # Unfree alleen per pakket, expliciet.
      unfreeToegestaan = [ "claude-code" "open-webui" ];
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
        modules = [ self.homeModules.dev ./home/deck.nix ];  # projecten-check: ok (bewuste config, zie CLAUDE.md)
      };

      nixosModules.basis = ./nixos/basis.nix;
      nixosModules.homelab = ./nixos/homelab;

      # nixos-rebuild switch --flake github:phendriksnl/nix#homelab --target-host root@<ip>
      nixosConfigurations.homelab = lib.nixosSystem {
        system = "x86_64-linux";
        specialArgs = { inherit unstable-voor; };
        modules = [
          sops-nix.nixosModules.sops
          disko.nixosModules.disko
          self.nixosModules.basis
          self.nixosModules.homelab
          { nixpkgs.config = config; }
          # Gebruiker ontwikkel (opencode/code-server) krijgt dezelfde dev-omgeving als nix develop.
          {
            homelab.ontwikkel.pakketten = devPakketten "x86_64-linux";
            homelab.ontwikkel.opencode = (unstable-voor "x86_64-linux").opencode;
          }
          ./nixos/machines/homelab
        ];
      };

      # Installatie-ISO met sshd + sleutel: daarna nixos-anywhere (scripts/maak-vm.sh).
      nixosConfigurations.installer = lib.nixosSystem {
        system = "x86_64-linux";
        modules = [ ./nixos/installer.nix ];
      };
      packages.x86_64-linux.installer-iso = self.nixosConfigurations.installer.config.system.build.isoImage;

      checks = forSystemen (system:
        let
          pkgs = pkgsVoor system;
          shell = self.devShells.${system}.dev;
        in
        {
          dev-shell = shell;

          # Unit-tests van de homelab-modules (puur evaluatie).
          homelab-tests =
            let fouten = import ./tests { inherit lib; homelabModule = self.nixosModules.homelab; sopsModule = sops-nix.nixosModules.sops; };
            in pkgs.runCommand "homelab-tests" { } (
              if fouten == [ ] then "touch $out"
              else "echo ${lib.escapeShellArg (builtins.toJSON fouten)}; exit 1");
        } // lib.optionalAttrs (system == "x86_64-linux") {
          # De homelab-VM moet volledig bouwen (o.a. sops-manifest: alle geheimen moeten bestaan).
          homelab-bouw = self.nixosConfigurations.homelab.config.system.build.toplevel;
          # Root-bestandssysteem groeit mee als de VM-schijf later groter wordt.
          homelab-root-groeit =
            assert lib.assertMsg self.nixosConfigurations.homelab.config.fileSystems."/".autoResize
              "fileSystems./.autoResize staat uit";
            pkgs.writeText "homelab-root-groeit" "ok";
          # De gegenereerde Caddyfile moet echt parsen (een kapotte reload laat de oude config draaien).
          homelab-caddy = pkgs.runCommand "homelab-caddy" { nativeBuildInputs = [ pkgs.caddy ]; } ''
            caddy adapt --adapter caddyfile --config ${self.nixosConfigurations.homelab.config.services.caddy.configFile} > $out
          '';
          # Schijfindeling voor nixos-anywhere en de installatie-ISO moeten evalueren.
          homelab-disko = pkgs.writeText "homelab-disko"
            (builtins.unsafeDiscardStringContext self.nixosConfigurations.homelab.config.system.build.diskoScript.drvPath);
          installer-eval = pkgs.writeText "installer-eval"
            (builtins.unsafeDiscardStringContext self.packages.x86_64-linux.installer-iso.drvPath);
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
