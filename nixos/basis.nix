# nixosModules.basis: wat elke machine van Patrick krijgt.
{ lib, pkgs, ... }:
let
  sleutels = [
    # ~/.ssh/id_ed25519.pub van Steam Deck / werkplek
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICBlphUAPpNaRKO2MRY1FVyUX1s8ADsFoe+OdIL1nuwo deck"
  ];
in
{
  time.timeZone = lib.mkDefault "Europe/Amsterdam";
  i18n.defaultLocale = lib.mkDefault "nl_NL.UTF-8";

  nix.settings = {
    experimental-features = [ "nix-command" "flakes" ];
    trusted-users = [ "root" "@wheel" ];
  };

  services.openssh = {
    enable = true;
    settings.PasswordAuthentication = false;
    settings.PermitRootLogin = "prohibit-password";
  };

  users.users.root.openssh.authorizedKeys.keys = sleutels;
  users.users.deck = {
    isNormalUser = true;
    extraGroups = [ "wheel" ];
    openssh.authorizedKeys.keys = sleutels;
  };
  security.sudo.wheelNeedsPassword = false;

  networking.firewall.enable = true;
  environment.systemPackages = with pkgs; [ git htop curl jq ];
}
