# nix

Publieke flake van Patrick: één bron voor mijn ontwikkelomgeving en mijn homelab-server. Dezelfde pakketlijst
voedt een tijdelijke dev-shell, een blijvende Home Manager-omgeving en de gebruiker `ontwikkel` op de server.
Een homelab-VM op Proxmox draait alle diensten achter één login (Authelia) en één voordeur (Caddy), elk per dienst
aan of uit te zetten.

| Wat | Commando |
|---|---|
| Tijdelijke dev-shell, overal | `nix develop github:phendriksnl/nix#dev` |
| Blijvende omgeving (Home Manager) | `home-manager switch --flake github:phendriksnl/nix#deck` |
| Homelab-server (NixOS-VM) | `nixos-rebuild switch --flake github:phendriksnl/nix#homelab` |

Status: in opbouw. Ontwerp: [docs/superpowers/specs/2026-12-13-nix-flake-design.md](docs/superpowers/specs/2026-12-13-nix-flake-design.md),
plannen in [docs/superpowers/plans/](docs/superpowers/plans/), uitrol van de VM in [docs/UITROL.md](docs/UITROL.md).

Geheimen staan alleen versleuteld (sops-nix) in deze repo.

## Opbouw van de flake

```mermaid
flowchart LR
    subgraph inputs["inputs"]
        nixpkgs["nixpkgs<br/>nixos-26.05"]
        unstable["nixpkgs-unstable<br/>(AI-agents)"]
        hm["home-manager<br/>release-26.05"]
        sops["sops-nix"]
        disko["disko"]
    end

    dev["pakketten/dev.nix<br/>één pakketlijst"]

    subgraph outputs["outputs"]
        shell["devShells.dev / default<br/>x86_64 + aarch64"]
        hmmod["homeModules.dev<br/>(home/dev.nix)"]
        deck["homeConfigurations.deck<br/>(+ home/deck.nix)"]
        basis["nixosModules.basis"]
        homelabmod["nixosModules.homelab<br/>basislaag + diensten/*"]
        homelab["nixosConfigurations.homelab<br/>(nixos/machines/homelab)"]
        installer["nixosConfigurations.installer<br/>→ packages.installer-iso"]
        checks["checks<br/>(tests/, bouw, Caddyfile, …)"]
    end

    nixpkgs --> dev
    unstable --> dev
    dev --> shell
    dev --> hmmod
    dev -- "homelab.ontwikkel.pakketten" --> homelab
    hm --> deck
    hmmod --> deck
    nixpkgs --> homelab
    sops --> homelab
    disko --> homelab
    basis --> homelab
    homelabmod --> homelab
    nixpkgs --> installer
    shell --> checks
    deck --> checks
    homelab --> checks
```

`#dev` en `homeModules.dev` gebruiken alleen `nixpkgs` en `nixpkgs-unstable`; serverinputs (sops-nix, disko) komen
alleen in de NixOS-configuraties.

### Homelab-module

```mermaid
flowchart TB
    internet["Gebruiker"] --> gw["Publieke gateway<br/>(TLS)"]
    gw --> caddy["Caddy<br/>vhost per dienst: &lt;sub&gt;.&lt;domein&gt;"]
    caddy -- "forward-auth / OIDC" --> authelia["Authelia"]
    authelia --> lldap["LLDAP<br/>gebruikers en groepen"]
    caddy --> diensten["Diensten<br/>homelab.diensten.&lt;naam&gt;"]
    diensten --> pg[("PostgreSQL<br/>db per dienst")]
    diensten --> restic["restic<br/>dagelijkse back-up"]
    diensten --> glance["Glance + Gatus<br/>overzicht en status"]
    sops["sops-nix<br/>geheimen/homelab.yaml"] -.-> authelia
    sops -.-> diensten
```

Elke dienst in `nixos/homelab/diensten/` meldt zich in `homelab.diensten` met subdomein, poort, soort login
(forward-auth of OIDC), database, back-uppaden en een tegel op het overzicht. Caddy, Authelia, PostgreSQL, restic
en het overzicht volgen daar automatisch uit. Alles is afgeleid van één variabele `homelab.domein`. TLS gebeurt op
de publieke gateway, of op de VM zelf (ACME DNS-01) als schakelaar.

## Diensten

| Dienst | Bestand | Wat |
|---|---|---|
| Overzicht | `overzicht.nix` | Glance-startpagina en Gatus-statuspagina, automatisch gevuld |
| Login | `lldap.nix`, `authelia.nix` | gebruikers/groepen en één login (OIDC en forward-auth) |
| AI | `diensten/ai.nix` | LiteLLM (OpenAI-compatibele gateway) en Open WebUI |
| Attic | `diensten/attic.nix` | eigen Nix-binary-cache |
| BookStack | `diensten/bookstack.nix` | wiki |
| Calibre-Web | `diensten/calibre-web.nix` | e-boeken |
| Forgejo | `diensten/forgejo.nix` | git, issues en Actions-runner |
| Home Assistant | `diensten/homeassistant.nix` | HAOS als VM in Incus |
| Incus | `diensten/incus.nix` | containers en VM's met web-UI |
| Matrix | `diensten/matrix.nix` | Tuwunel en Element web |
| MediaMTX | `diensten/mediamtx.nix` | streams (HLS, RTSP, RTMP, WebRTC) |
| Miniflux | `diensten/miniflux.nix` | RSS-lezer |
| Ontwikkel | `diensten/ontwikkel.nix` | opencode en code-server in de browser |
| Paperless-ngx | `diensten/paperless.nix` | documentarchief met OCR |
| Readeck | `diensten/readeck.nix` | later-lezen |
| The Lounge | `diensten/thelounge.nix` | IRC-client |
| Vaultwarden | `diensten/vaultwarden.nix` | wachtwoordkluis |
| whoami | `diensten/whoami.nix` | rookproef (standaard uit) |

De diensten in `diensten/` staan standaard aan (`homelab.standaardDiensten`, behalve whoami); per dienst uit te
zetten met
`homelab.diensten.<naam>.enable = false`.

## Indeling

```
flake.nix
├── pakketten/dev.nix  de ene pakketlijst (devShell + Home Manager)
├── home/              Home Manager-modules
├── nixos/             basis, homelab-modules, machines
├── geheimen/          sops-versleutelde geheimen
├── scripts/           hulpscripts (VM aanmaken e.d.)
├── tests/             evaluatietests van de homelab-modules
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

## Homelab-VM

Aanmaken en installeren gaat met `scripts/maak-vm.sh` (Proxmox-VM, installatie-ISO met sshd, daarna
nixos-anywhere); geheimen zet je met `scripts/geheim.sh`. Het volledige stappenplan, inclusief de eerste keer per
dienst, staat in [docs/UITROL.md](docs/UITROL.md). Daarna:

```sh
nixos-rebuild switch --flake github:phendriksnl/nix#homelab --target-host root@<ip>
```

## Testen

```sh
nix flake check
```

De checks bouwen onder meer de dev-shell en controleren dat alle tools erin zitten, draaien de evaluatietests in
`tests/`, bouwen de homelab-VM en de Home Manager-omgeving, laten de gegenereerde Caddyfile door `caddy adapt`
gaan en evalueren de disko-indeling en de installatie-ISO.

## ori

ori (OpenRouter, "Run coding agents through OpenRouter") staat niet in nixpkgs en heeft geen publieke
GitHub-repo of release-URL om een Nix-derivation op te bouwen (gecontroleerd 2026-12-13). Het blijft daarom
buiten de pakketlijst: installeer het met de eigen installer van OpenRouter (komt in `~/.local/bin/ori`) en
werk bij met `ori update`.

## Licentie

MIT, zie [LICENSE](LICENSE).
