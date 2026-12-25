# CLAUDE.md / AGENTS.md: nix

Instructies voor AI-agents en mensen die hier werken. `AGENTS.md` is een symlink naar dit bestand.

## In één alinea

Publieke Nix-flake met twee kanten. Eén pakketlijst (`pakketten/dev.nix`) voedt een tijdelijke dev-shell
(`devShells.dev`, x86_64 + aarch64), een blijvende Home Manager-omgeving (`homeModules.dev`,
`homeConfigurations.deck`) en de gebruiker `ontwikkel` op de server. Daarnaast `nixosConfigurations.homelab`: een
all-in-one NixOS-VM op Proxmox met Caddy als voordeur, Authelia + LLDAP als login, PostgreSQL, restic en
Glance/Gatus, en per dienst een module in `nixos/homelab/diensten/`. Geheimen alleen versleuteld via sops-nix.
Ontwerp in `docs/superpowers/specs/`, plannen in `docs/superpowers/plans/`, uitrol in `docs/UITROL.md`.

## Taal en stijl

- Docs, commentaar, optiebeschrijvingen en commitberichten in het **Nederlands**; Nix-namen grotendeels ook
  (`homelab.diensten`, `homelab.domein`, `forSystemen`, `pkgsVoor`). Volg de stijl van het bestand.
- Elk Nix-bestand begint met een commentaarregel die zegt wat het is.
- Inputs: `nixos-26.05` + `nixos-unstable` (alleen snel bewegende AI-agents), home-manager `release-26.05`,
  sops-nix en disko. Unfree alleen per pakket via `unfreeToegestaan` in `flake.nix`.

## Harde regels

1. **Deze repo is publiek.** Geen interne IP-adressen, hostnamen van privé-infrastructuur, persoonsnamen,
   e-mailadressen of thuispaden toevoegen in code, docs, tests of commitberichten. Machine-specifieke waarden horen
   alleen in `nixos/machines/homelab/`; in tests en voorbeelden `example.org` en RFC 5737-adressen.
2. **Geheimen alleen via sops.** Nooit leesbaar in git of de Nix-store. Nieuw geheim: `scripts/geheim.sh <a/b/c>`
   (waarde via stdin naar sops). Diensten lezen geheimen via `sops.secrets`-paden, niet via Nix-strings.
   `geheimen/homelab.yaml` niet handmatig ontsleuteld wegschrijven; `.sops.yaml` alleen bewust wijzigen.
3. `devShells` en `homeModules.dev` gebruiken alleen `nixpkgs` en `nixpkgs-unstable`; serverinputs (sops-nix,
   disko) komen nooit in de dev-kant. `homeModules.dev` moet ook met kale nixpkgs werken (check `home-module-los`).
4. `homelab.domein` is de enige plek van het domein; niets anders hardcodet het (er is een test voor).
5. Nieuwe dienst = één bestand in `nixos/homelab/diensten/` dat zich in `homelab.diensten.<naam>` meldt
   (subdomein, poort, `auth`, database, back-uppaden, tegel). Caddy, Authelia, Postgres, restic en het overzicht
   volgen daaruit; geen losse vhosts of handwerk daarbuiten.
6. Niet uitrollen (`nixos-rebuild --target-host`, `scripts/maak-vm.sh`, `home-manager switch`) zonder expliciete
   opdracht. `maak-vm.sh` maakt een VM en wist de schijf ervan.

## Kaart

| Pad | Wat |
|---|---|
| `flake.nix` | inputs, outputs (devShells, homeModules/-Configurations, nixosModules, nixosConfigurations, installer-ISO) en alle `checks` |
| `pakketten/dev.nix` | de ene pakketlijst (agents uit unstable, runtimes, CLI-tools); valt per platform weg via `meta.platforms` |
| `home/dev.nix`, `home/deck.nix` | Home Manager-module (shell, git, direnv; opties `ik.naam`/`ik.email`) en de eigen gebruiker |
| `nixos/basis.nix` | `nixosModules.basis`: gemeenschappelijke systeeminstellingen |
| `nixos/homelab/` | `nixosModules.homelab`: `opties.nix` (optieboom `homelab.*`), `caddy`, `lldap`, `authelia`, `postgres`, `restic`, `overzicht` (Glance + Gatus) |
| `nixos/homelab/diensten/` | één module per dienst, automatisch geïmporteerd (ai, attic, forgejo, incus, homeassistant, matrix, …) |
| `nixos/machines/homelab/` | machinewaarden: hardware, netwerk, schijf (disko) |
| `nixos/installer.nix` | installatie-ISO met sshd voor nixos-anywhere |
| `geheimen/homelab.yaml`, `.sops.yaml` | sops-versleutelde geheimen en wie ze mag lezen |
| `scripts/` | `geheim.sh` (geheim toevoegen), `maak-vm.sh` (Proxmox-VM aanmaken en installeren) |
| `tests/` | pure evaluatietests van de homelab-modules (`default.nix` geeft een lijst fouten; leeg = goed) |
| `docs/` | `UITROL.md` (stappenplan, eerste keer per dienst), `superpowers/specs` en `superpowers/plans` |

## Bouwen, testen, uitrollen

```sh
nix develop .#dev                     # dev-shell uit de werkkopie
nix flake check                       # alle checks (zwaar: bouwt o.a. de hele homelab-VM)
nix build .#checks.x86_64-linux.homelab-tests   # alleen de evaluatietests (licht)
nix build .#checks.x86_64-linux.homelab-caddy   # gegenereerde Caddyfile door `caddy adapt`
```

Checks in `flake.nix`: `dev-shell`, `dev-tools` (alle tools in de shell), `homelab-tests`, `homelab-bouw`,
`homelab-root-groeit`, `homelab-caddy`, `homelab-disko`, `installer-eval`, `home-deck`, `home-module-los`, `home-pad`.
Uitrollen staat in `docs/UITROL.md` (`nixos-rebuild switch --flake .#homelab --target-host root@<ip>`); alleen op verzoek.

## Controleren voor je klaar bent

- Eerst de lichte check (`homelab-tests`), daarna `nix flake check` als de wijziging de VM of de dev-shell raakt.
  Nieuwe tool in de pakketlijst? Ook toevoegen aan de `dev-tools`-check.
- Nieuwe optie of dienst: test in `tests/` toevoegen (zie `tests/diensten.nix`, `tests/caddy.nix`).
- `git diff` nalopen op adressen, namen, e-mailadressen en onversleutelde geheimen (regel 1 en 2).
- Geen zware builds (`nix flake check`, `nix build`) naast andere builds draaien.
