# homeModules.dev: de dev-pakketlijst + shell/git/direnv-config, bruikbaar op elke Linux-machine.
# De flake roept dit bestand aan met { unstable-voor } zodat de module met elke pkgs werkt.
{ unstable-voor }:
{ config, lib, pkgs, ... }:
{
  options.ik = {
    naam = lib.mkOption { type = lib.types.str; description = "Naam voor git-commits."; };
    email = lib.mkOption { type = lib.types.str; description = "E-mailadres voor git-commits."; };
  };

  config = {
    home.packages = import ../pakketten/dev.nix {
      inherit pkgs;
      unstable = unstable-voor pkgs.stdenv.hostPlatform.system;
    };

    # Bestaande paden blijven werken na de overstap (ori staat in ~/.local/bin, rustup in ~/.cargo/bin).
    home.sessionPath = [ "$HOME/.local/bin" "$HOME/.cargo/bin" ];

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
      # Op niet-NixOS (SteamOS, Debian) laadt dit Nix ook in niet-login-shells.
      initExtra = ''
        if [ -e "$HOME/.nix-profile/etc/profile.d/nix.sh" ] && [ ! -e /etc/NIXOS ]; then
          . "$HOME/.nix-profile/etc/profile.d/nix.sh"
        fi
      '';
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
