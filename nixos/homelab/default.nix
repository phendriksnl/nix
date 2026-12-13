# nixosModules.homelab: de optieboom + basislaag. Diensten zetten zichzelf in homelab.diensten.
{
  imports = [
    ./opties.nix
    ./caddy.nix
    ./lldap.nix
    ./authelia.nix
    ./postgres.nix
    ./restic.nix
    ./overzicht.nix
    ./diensten/whoami.nix
  ];
}
