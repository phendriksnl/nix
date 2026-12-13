# nixosModules.homelab: de optieboom + basislaag. Diensten zetten zichzelf in homelab.diensten;
# elk .nix-bestand in ./diensten wordt automatisch geïmporteerd.
let
  diensten = builtins.attrNames (builtins.readDir ./diensten);
in
{
  imports = [
    ./opties.nix
    ./caddy.nix
    ./lldap.nix
    ./authelia.nix
    ./postgres.nix
    ./restic.nix
    ./overzicht.nix
  ] ++ map (f: ./diensten + "/${f}") (builtins.filter (f: builtins.match ".*\\.nix" f != null) diensten);
}
