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

## Home Manager (blijvend)

```sh
nix run home-manager/release-26.05 -- switch -b hm-oud --flake github:phendriksnl/nix#deck
```

- `-b hm-oud`: bestaande bestanden (zoals `~/.bashrc`) worden hernoemd naar `*.hm-oud` in plaats van dat de
  switch stopt. Zet daarna eigen regels die je mist in `home/`.
- Overstap vanaf `nix profile`: haal eerst dubbele pakketten weg (`nix profile list`, dan
  `nix profile remove <naam>`), anders botsen ze met Home Manager.
- Op een andere machine/gebruiker of vanuit een andere flake: gebruik `inputs.nix.homeModules.dev` en zet
  `ik.naam`/`ik.email`. De module werkt met elke nixpkgs (unstable-agents en unfree claude-code regelt hij
  zelf).
- Paden uit de oude opzet blijven: `~/.local/bin`, `~/.cargo/bin`, en op niet-NixOS wordt het Nix-profiel
  ook in niet-login-shells geladen.
- gemini-cli geeft een waarschuwing (upstream vervangen door Antigravity CLI); staat er nog in tot er een
  opvolger in nixpkgs is.

## ori

ori (OpenRouter, "Run coding agents through OpenRouter") staat niet in nixpkgs en heeft geen publieke
GitHub-repo of release-URL om een Nix-derivation op te bouwen (gecontroleerd 2026-12-13). Het blijft daarom
buiten de pakketlijst: installeer het met de eigen installer van OpenRouter (komt in `~/.local/bin/ori`) en
werk bij met `ori update`.
