# DE pakketlijst: gedeeld door devShells.<sys>.dev en homeModules.dev.
# Aanroep: import ./pakketten/dev.nix { inherit pkgs unstable; }
#   unstable = nixpkgs-unstable voor hetzelfde systeem, met claude-code als toegestane unfree.
# Pakketten waarvan meta.platforms dit systeem uitsluit vallen weg.
{ pkgs, unstable }:
let
  lib = pkgs.lib;
  u = unstable;

  # Snel bewegende tools: uit unstable.
  agents = [ u.claude-code u.opencode u.codex u.gemini-cli u.aider-chat u.pi-coding-agent ];

  runtimes = with pkgs; [ nodejs bun uv python3 rustup zig cargo-zigbuild go gcc ];

  cli = (with pkgs; [
    git gh lazygit delta fd ripgrep fzf bat eza zoxide jq yq-go btop tmux ast-grep
    shellcheck websocat direnv nix-direnv ttyd
  ]) ++ [ u.tuios ];

  lsp = with pkgs; [ typescript-language-server typescript pyright gopls clang-tools ];

  hardware = with pkgs; [ esptool android-tools ];

  nixIt = with pkgs; [ sops age nix-output-monitor nvd nixos-rebuild-ng ];
in
builtins.filter (lib.meta.availableOn pkgs.stdenv.hostPlatform)
  (agents ++ runtimes ++ cli ++ lsp ++ hardware ++ nixIt)
