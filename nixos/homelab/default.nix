# nixosModules.homelab: de optieboom + basislaag. Diensten zetten zichzelf in homelab.diensten.
{
  imports = [
    ./opties.nix
    ./caddy.nix
  ];
}
