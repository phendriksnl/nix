# homeModules.dev: de dev-pakketlijst + shell/git/direnv-config, bruikbaar op elke Linux-machine.
# Verwacht pkgs met overlay `unstable` (de flake zet die via nixpkgs.overlays).
{ config, lib, pkgs, ... }:
{
  options.ik = {
    naam = lib.mkOption { type = lib.types.str; description = "Naam voor git-commits."; };
    email = lib.mkOption { type = lib.types.str; description = "E-mailadres voor git-commits."; };
  };

  config = {
    home.packages = import ../pakketten/dev.nix pkgs;

    programs.git = {
      enable = true;
      settings = {
        user.name = config.ik.naam;
        user.email = config.ik.email;
        init.defaultBranch = "main";
        pull.rebase = true;
      };
    };
    programs.delta = {
      enable = true;
      enableGitIntegration = true;
    };

    programs.bash = {
      enable = true;
      shellAliases = {
        ll = "eza -la --git --icons=auto";
        lt = "eza --tree --level=2";
        cat = "bat --paging=never --style=plain";
        lg = "lazygit";
      };
    };
    programs.zoxide.enable = true;
    programs.fzf.enable = true;
    programs.direnv = {
      enable = true;
      nix-direnv.enable = true;
    };
  };
}
