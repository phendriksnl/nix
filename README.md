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
