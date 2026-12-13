# Ontwerp: publieke flake `phendriksnl/nix` (dev + homelab-server)

Datum: 2026-12-13 · Status: goedgekeurd door Patrick (2026-12-13)

## Waarom

Servers en werkomgevingen voortaan snel en reproduceerbaar neerzetten vanuit één publieke flake.
Twee gebruiksvormen die los van elkaar werken:

1. **Dev**: het complete ontwikkel-/IT-gereedschap op elke machine, met één commando, zonder serverzaken.
2. **Server**: één NixOS-machine op Proxmox met álle homelab-diensten, die naadloos op elkaar aansluiten
   (één login, één voordeur, gedeelde database, back-up, overzicht) en per dienst aan/uit te zetten zijn.

Forgejo op deze machine wordt de plek voor hobbyprojecten, wiki's en issues.

## Doelen

- Publieke GitHub-repo `phendriksnl/nix`, zonder token bereikbaar.
- `nix develop github:phendriksnl/nix#dev` → tijdelijke shell met alle dev-tools.
- `home-manager switch --flake github:phendriksnl/nix#deck` → blijvende omgeving incl. shellconfig.
- devShell en Home Manager gebruiken **dezelfde pakketlijst** (één bron).
- `nixosConfigurations.homelab`: één Proxmox-VM, elke dienst als `homelab.diensten.<naam>.enable`.
- Eén variabele **`homelab.domein`** (standaard `lab.barfu.nl`); subdomeinen, OIDC-redirects en
  afzenders volgen daaruit.
- Voorkeur per dienst: **NixOS-module** → anders **Incus** (web-UI aan).
- Waar beschikbaar **lichte (bij voorkeur Rust-)alternatieven** (Tuwunel i.p.v. Synapse, enz.).
- Geheimen versleuteld in de repo met **sops-nix** (age).

## Niet-doelen (nu)

- Geen datamigratie: de machine start **kaal**; migreren komt later per dienst.
- De bestaande containerconfigs blijven in de privé-homelab-repo en worden niet publiek.
- Eigen apps (spil, kaartpraat, vertoon, escalatieplanner) nog niet.
- Geen Kanidm, FreshRSS, Synapse, Wallabag, asterisk, odoo, surrealdb.

## Anti-doelen

- `#dev` mag de serverconfig niet hoeven te bouwen of evalueren.
- Onversleutelde geheimen of privésleutels in de publieke repo.
- Een dienst aanzetten en daarna nog met de hand moeten koppelen (login, proxy, DB, back-up).
- Topologie van het bestaande homelab (interne IP's, containernummers) in deze repo.

## Aanpak (gekozen: A)

| | Aanpak | Afweging |
|---|---|---|
| **A** ✔ | Eén publieke repo: dev + servermodules + deze ene machine; geheimen via sops-nix | Eén plek, geen token; lekt alleen IP van deze VM en subdomeinnamen (staan toch in publieke DNS) |
| B | Publieke repo (dev + modules) + privérepo met concrete machine/geheimen | Netter afgeschermd, maar twee repo's en toch weer een token voor server-setup |
| C | Ook bestaande homelab-configs publiek | Valt af: hele netwerkkaart op straat |

## Besluiten van Patrick (2026-12-13)

- Aanpak A, repo publiek.
- `homelab.domein = "lab.barfu.nl"`, maar overal via de variabele.
- LLDAP + Authelia; **Kanidm wordt uiteindelijk overal vervangen** → Authelia ontwerpen als toekomstige
  centrale login (ook bruikbaar voor sites buiten deze VM).
- Toegang loopt nu via de **bestaande publieke Caddy-gateway** (TLS daar, pass-through, alleen Authelia
  beslist over toegang). De optie voor **eigen TLS op de VM (ACME DNS-01)** blijft bestaan als schakelaar.
- Tuwunel en andere lichte Rust-tools waar beschikbaar.
- LiteLLM (OpenAI-compatibele gateway naar OpenRouter e.a.) + Open WebUI; lokale agents opencode en ori.
- Home Assistant: nieuwe, volledige HAOS-installatie als VM in Incus.
- Ruime resources voor de VM.

## Calls van de ontwerper (te corrigeren)

- **Mail**: Authelia-notifier voorlopig `filesystem`; SMTP-instellingen (naar de eigen Stalwart) staan klaar
  als optie `homelab.mail.*`, standaard uit.
- **Niet-HTTP-poorten** (Forgejo-SSH, MediaMTX RTMP/RTSP/WebRTC-UDP): alleen LAN/VPN, firewall op de VM.
- **Matrix**: `server_name = homelab.domein` (vast zodra er gebruikers zijn!), client-/server-delegatie via
  `.well-known` op het basisdomein; federatie standaard uit.
- **HAOS**: losse nieuwe instantie; USB/Zigbee-passthrough pas als hij de huidige HA vervangt.
- **Wallabag → Readeck** (Go, NixOS-module) — scheelt een Incus-container.
- **Homepage → Glance** (Go, NixOS-module).
- **Monitoring**: Gatus (status) standaard aan; VictoriaMetrics + Grafana als optie, standaard uit.

## Indeling van de flake

```
flake.nix
├── lib/              mkDienst e.d.
├── pakketten/dev.nix DE pakketlijst: pkgs -> [ ... ]
├── home/             homeModules.dev (pakketten + bash/git/direnv-config)
├── nixos/
│   ├── basis.nix
│   ├── homelab/      nixosModules.homelab: optie-boom homelab.* + één bestand per dienst
│   └── machines/homelab/
├── geheimen/         sops (*.yaml versleuteld) + .sops.yaml in de root
├── scripts/          maak-vm.sh e.d.
└── docs/
```

Outputs:

- `devShells.<sys>.{default,dev}` voor x86_64-linux en aarch64-linux.
- `homeConfigurations.deck` (x86_64-linux), `homeModules.dev`.
- `nixosModules.{basis,homelab}`, `nixosConfigurations.homelab`.
- `packages.x86_64-linux.homelab-image` — Proxmox-VM-image.
- `checks` — evaluatie van alle configuraties + devShell-build.

Inputs: `nixpkgs` (nixos-26.05), `nixpkgs-unstable` (snel bewegende agents), `home-manager`
(release-26.05), `sops-nix`. Geen `git+file`-inputs.

## Dev-deel

Pakketlijst:

- Agents: claude-code (unfree, expliciet toegestaan), opencode, codex, gemini-cli, aider, pi-coding-agent;
  **ori** zit niet in nixpkgs → eigen derivation van de release als dat lukt, anders documenteren.
- Runtimes: nodejs, bun, uv, python3, rustup, zig, cargo-zigbuild, go, gcc.
- CLI: git, gh, lazygit, delta, fd, ripgrep, fzf, bat, eza, zoxide, jq, yq-go, btop, tmux, ast-grep,
  shellcheck, websocat, direnv + nix-direnv, tuios, ttyd.
- LSP: typescript-language-server, typescript, pyright, gopls, clang-tools.
- Hardware/IoT: esptool, android-tools.
- Nix/IT: sops, age, nix-output-monitor, nvd, nixos-rebuild-ng.

Home Manager: bash-config (zoxide/fzf/aliases), git (naam/e-mail via optie), direnv + nix-direnv.

## Server-deel

### De machine

- Proxmox-**VM**: 6 vCPU (type host, geneste virtualisatie), 24 GB RAM, 250 GB schijf; VMID/IP in
  `nixos/machines/homelab/default.nix`.
- NixOS 26.05; uitrol met `nixos-rebuild switch --flake github:phendriksnl/nix#homelab --target-host`.

### Basislaag (aan met `homelab.enable`)

| Laag | Keuze |
|---|---|
| Voordeur | Caddy; `homelab.tls.modus = "achter-proxy"` (HTTP, vertrouwt gateway-IP) of `"acme-dns"` (eigen wildcard-cert) |
| Gebruikers | LLDAP (groepen `homelab_admins`, `homelab_users`) |
| Login/SSO | Authelia: OIDC-provider + forward-auth; gebruikers uit LLDAP |
| Database | PostgreSQL, per dienst eigen DB + rol |
| Back-up | restic; doel via optie (standaard lokaal pad) |
| Overzicht | Glance, alleen aangezette diensten |
| Status | Gatus |
| Geheimen | sops-nix (host-age-sleutel + Patricks age-sleutel) |

### Diensten

| Dienst | Bron | Sub | Standaard |
|---|---|---|---|
| Forgejo + Actions-runner | NixOS | `git` | aan |
| Miniflux | NixOS | `rss` | aan |
| Paperless-ngx | NixOS | `papier` | aan |
| BookStack | NixOS | `wiki` | aan |
| Tuwunel + Element web | NixOS | `matrix`, `chat` | aan |
| Calibre-Web | NixOS | `boeken` | aan |
| The Lounge | NixOS | `irc` | aan |
| MediaMTX | NixOS | `stream` | aan |
| Vaultwarden | NixOS | `kluis` | aan |
| Readeck | NixOS | `lees` | aan |
| LiteLLM | NixOS | `llm` | aan |
| Open WebUI | NixOS | `ai` | aan |
| opencode (server) + ori | NixOS/HM | `code` | aan |
| code-server | NixOS | `ide` | aan |
| Attic (binary cache) | NixOS | `cache` | aan |
| Incus + web-UI | NixOS | `incus` | aan |
| Home Assistant OS | Incus-VM | `ha` | aan |
| VictoriaMetrics + Grafana | NixOS | `grafiek` | uit |
| Stalwart | NixOS | `post` | uit |

Subdomeinen zijn per dienst een optie (`sub`).

### "Naadloos"

Eén dienstbeschrijving (`mkDienst`) levert: Caddy-vhost → lokale poort; Authelia-OIDC-client of
forward-auth-regel + toegangsgroep; PostgreSQL-DB/rol; restic-paden; Glance-tegel en Gatus-check.
De flake exporteert ook de lijst actieve subdomeinen (`homelab.export.subdomeinen`) zodat de gateway-config
elders gegenereerd kan worden.

### Incus

Preseed (bridge `incusbr0`, storage op de VM-schijf), web-UI achter Authelia. Instanties (HAOS) declaratief
in de flake; een idempotente systemd-unit maakt ontbrekende aan. Caddy proxyt naar het bridge-IP.

## Uitrol

1. Repo publiek op GitHub.
2. `nix build .#homelab-image` → `scripts/maak-vm.sh` maakt de VM op Proxmox.
3. Host-age-sleutel in `.sops.yaml`, geheimen versleutelen, `nixos-rebuild`.
4. LLDAP-admin + gebruiker + groepen (eenmalig, gedocumenteerd).
5. Gateway-site(s) + DNS `*.lab.barfu.nl` → gateway (privé-homelab-repo).

## Aan de bouwer

`mkDienst`-interface, poorten, image-formaat, VM-script, ori-verpakking, OIDC-native vs forward-auth per dienst.
