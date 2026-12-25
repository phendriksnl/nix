# Plan 1: repo-skelet + dev-omgeving

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** `nix develop github:phendriksnl/nix#dev` en `home-manager switch --flake github:phendriksnl/nix#deck` werken vanaf elke machine.

**Architecture:** Plain flake (geen flake-parts). Eén pakketlijst `pakketten/dev.nix` (`pkgs -> [ drv ]`) wordt gebruikt door `devShells.<sys>.dev` en door `homeModules.dev`. Agents uit `nixpkgs-unstable`, de rest uit `nixos-26.05`.

**Tech Stack:** Nix flakes, nixpkgs nixos-26.05 + unstable, home-manager release-26.05.

**Spec:** `docs/superpowers/specs/2026-12-13-nix-flake-design.md`

## Global Constraints

- Repo publiek: geen geheimen, geen interne IP's of containernummers van het bestaande homelab.
- Geen `git+file`-inputs.
- Systemen devShell: `x86_64-linux`, `aarch64-linux`. homeConfigurations.deck: `x86_64-linux`.
- Unfree alleen expliciet per pakket toegestaan (`allowUnfreePredicate`), nu alleen `claude-code`.
- Documentatie en commentaar in het Nederlands.
- Op de werkplek is geen KVM: tests zijn evaluaties/builds, geen NixOS-VM-tests.

## Review Focus

- `nix develop …#dev` op aarch64: een pakket dat daar niet bestaat mag de shell niet breken → lijst filtert op `meta.platforms` (test in Task 2).
- Een dev-gebruiker mag geen server-inputs (sops-nix) hoeven op te halen → `devShells` gebruikt alleen nixpkgs/nixpkgs-unstable (Task 2, check op `inputs`).
- `home-manager switch` op een machine met bestaande `~/.bashrc` (Steam Deck) mag niet stuk gaan → `home.file`-botsingen: `programs.bash` met `backupFileExtension = "hm-oud"` (Task 3).
- git-identiteit niet hardcoded in een publieke module → opties `ik.naam`/`ik.email`, waarden alleen in `homeConfigurations.deck` (Task 3).
- `ori` ontbreekt in nixpkgs → de lijst moet evalueren ook als ori-verpakking faalt; ori zit in een aparte, optionele lijst (Task 4).

---

### Task 1: Repo-skelet en flake met lege outputs

**Files:**
- Create: `flake.nix`, `README.md`, `.gitignore`, `LICENSE` (MIT)

**Interfaces:**
- Produces: inputs `nixpkgs`, `nixpkgs-unstable`, `home-manager` (follows nixpkgs); helper `forSystemen = f: lib.genAttrs [ "x86_64-linux" "aarch64-linux" ] f`; `pkgsVoor = system: import nixpkgs { inherit system; config.allowUnfreePredicate = p: builtins.elem (lib.getName p) [ "claude-code" ]; overlays = [ (_: _: { unstable = import nixpkgs-unstable { inherit system; config.allowUnfreePredicate = …zelfde…; }; }) ]; }`.

- [ ] **Step 1:** Schrijf `flake.nix` met bovenstaande inputs/helpers en `outputs.checks = {}`.
- [ ] **Step 2:** Run `nix flake check` → Expected: geen fouten; `flake.lock` aangemaakt.
- [ ] **Step 3:** README: doel, de twee commando's (dev/HM), mappenoverzicht uit de spec.
- [ ] **Step 4:** Commit `feat: flake-skelet`.

### Task 2: Pakketlijst + devShell

**Files:**
- Create: `pakketten/dev.nix`
- Modify: `flake.nix` (devShells, checks)

**Interfaces:**
- Produces: `pakketten/dev.nix :: pkgs -> [ derivation ]` — gefilterd met `lib.meta.availableOn pkgs.stdenv.hostPlatform`. Agents (claude-code, opencode, codex, gemini-cli) uit `pkgs.unstable`.
- Produces: `devShells.<sys>.dev` en `.default` (zelfde), `shellHook` die `dev-omgeving geladen` print.

Inhoud lijst = sectie "Dev-deel" van de spec (agents, runtimes, CLI, LSP, hardware, Nix/IT), exclusief ori.

- [ ] **Step 1: Failing check** in `flake.nix`: `checks.<sys>.dev-shell = devShells.<sys>.dev` en `checks.x86_64-linux.dev-tools` = `runCommand` die in een omgeving met de lijst `rg --version && fd --version && gh --version && opencode --version && claude --version && nix-direnv` (bestaat-check via `command -v`) draait.
- [ ] **Step 2:** `nix flake check` → FAIL (lijst bestaat nog niet).
- [ ] **Step 3:** Schrijf `pakketten/dev.nix`; koppel in devShells.
- [ ] **Step 4:** `nix flake check` → PASS; `nix develop .#dev -c sh -c 'command -v lazygit tuios zig'` → drie paden.
- [ ] **Step 5:** Test dat de devShell geen sops-nix nodig heeft: `nix flake metadata --json | jq '.locks.nodes | keys'` mag in deze fase alleen `nixpkgs nixpkgs-unstable home-manager root` bevatten (latere inputs worden niet in devShells gerefereerd; noteer dit in README).
- [ ] **Step 6:** `nix eval .#devShells.aarch64-linux.dev.drvPath` → evalueert zonder fout.
- [ ] **Step 7:** Commit `feat: dev-pakketlijst en devShell`.

### Task 3: Home Manager-module + homeConfigurations.deck

**Files:**
- Create: `home/dev.nix`, `home/deck.nix`
- Modify: `flake.nix` (homeModules.dev, homeConfigurations.deck, checks)

**Interfaces:**
- Consumes: `pakketten/dev.nix`.
- Produces: `homeModules.dev` met opties `ik.naam :: str`, `ik.email :: str`; zet `home.packages = import ../pakketten/dev.nix pkgs`, `programs.git` (userName/userEmail uit `ik.*`, delta aan), `programs.bash` (zoxide, fzf, aliases `ls=eza`, `cat=bat`, `lg=lazygit`), `programs.direnv` + `nix-direnv`, `programs.zoxide`, `programs.fzf`.
- Produces: `homeConfigurations.deck` (user `deck`, home `/home/deck`, stateVersion "26.05", `ik.naam = "Patrick Hendriks"`; `ik.email` = no-reply-adres van GitHub, niet het privéadres). <!-- projecten-check: ok -->

- [ ] **Step 1: Failing check:** `checks.x86_64-linux.home-deck = homeConfigurations.deck.activationPackage`.
- [ ] **Step 2:** `nix flake check` → FAIL.
- [ ] **Step 3:** Schrijf modules.
- [ ] **Step 4:** `nix flake check` → PASS; `nix build .#homeConfigurations.deck.activationPackage` → `result/activate` bestaat.
- [ ] **Step 5:** Op de werkplek droog draaien: `nix run home-manager/release-26.05 -- build --flake .#deck` → slaagt. (Echte `switch` doet Patrick zelf; bestaande `nix profile`-pakketten botsen anders.)
- [ ] **Step 6:** README: overstap vanaf `nix profile` (eerst `nix profile remove` van dubbele pakketten), `backupFileExtension`.
- [ ] **Step 7:** Commit `feat: home-manager-profiel deck`.

### Task 4: ori verpakken (optioneel onderdeel)

**Files:**
- Create: `pakketten/ori.nix`
- Modify: `pakketten/dev.nix`

**Interfaces:**
- Produces: `pkgs.callPackage ./ori.nix {}` → derivation met `bin/ori`, of het bestand bestaat niet en README legt uit waarom.

- [ ] **Step 1:** Zoek de herkomst/release van ori (`ori --help`, `~/.local/bin/ori`, installatiescript) en of er een statische Linux-release met vaste URL is.
- [ ] **Step 2:** Zo ja: `fetchurl` + `autoPatchelfHook`/`installBin`; check `ori-versie` = `runCommand` met `ori --version`. Zo nee: stop, noteer in README hoe ori handmatig komt, en sla Step 3–4 over.
- [ ] **Step 3:** Toevoegen aan lijst, alleen voor `x86_64-linux`.
- [ ] **Step 4:** `nix flake check` → PASS. Commit `feat: ori verpakt`.

### Task 5: Publiceren

- [ ] **Step 1:** `grep -rnE '10\.10\.|/home/deck/p2000' .` (plus een zoekactie op het privé-e-mailadres) → geen treffers buiten toegestane plekken. <!-- projecten-check: ok -->
- [ ] **Step 2:** `gh repo create phendriksnl/nix --public --source . --push` (al gedaan bij het plannen: dan alleen `git push`).
- [ ] **Step 3:** Vanaf een schone map: `nix develop github:phendriksnl/nix#dev -c rg --version` → werkt zonder token.
