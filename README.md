# nix

Publieke flake van Patrick: één bron voor mijn ontwikkelomgeving en mijn homelab-server.

| Wat | Commando |
|---|---|
| Tijdelijke dev-shell, overal | `nix develop github:phendriksnl/nix#dev` |
| Blijvende omgeving (Home Manager) | `home-manager switch --flake github:phendriksnl/nix#deck` |
| Homelab-server (NixOS-VM) | `nixos-rebuild switch --flake github:phendriksnl/nix#homelab` |

Status: in opbouw. Ontwerp: [docs/superpowers/specs/2026-12-13-nix-flake-design.md](docs/superpowers/specs/2026-12-13-nix-flake-design.md),
plannen in [docs/superpowers/plans/](docs/superpowers/plans/).

Geheimen staan alleen versleuteld (sops-nix) in deze repo.

## Indeling

```
flake.nix
├── pakketten/dev.nix  de ene pakketlijst (devShell + Home Manager)
├── home/              Home Manager-modules
├── nixos/             basis, homelab-modules, machines
├── geheimen/          sops-versleutelde geheimen
├── scripts/           hulpscripts (VM aanmaken e.d.)
└── docs/
```

## Dev-shell

`nix develop github:phendriksnl/nix#dev` haalt alleen `nixpkgs` en `nixpkgs-unstable` op; serverzaken
(sops-nix e.d.) worden nooit in `devShells` gebruikt. Werkt op x86_64-linux en aarch64-linux; pakketten
die op een platform niet bestaan vallen automatisch weg. De lijst staat in `pakketten/dev.nix`.
