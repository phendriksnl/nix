# Plan 2: server-basislaag (VM, sops, Caddy, LLDAP, Authelia, PostgreSQL, mkDienst)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** `nixosConfigurations.homelab` boot als Proxmox-VM met de complete basislaag, zodat in plan 3 elke dienst met één `mkDienst`-aanroep inhaakt.

**Architecture:** `nixosModules.homelab` definieert de optie-boom `homelab.*`. Een dienstmodule declareert zichzelf in `homelab.diensten.<naam>` (sub, poort, auth, db, paden). Basismodules (caddy, authelia, postgres, restic, glance, gatus) lezen die attrset en genereren hun config. Dat is `mkDienst` als datamodel, niet als functie: de modules zijn de consumenten.

**Tech Stack:** NixOS 26.05, sops-nix, Caddy, LLDAP, Authelia, PostgreSQL 17, restic, Glance, Gatus.

**Spec:** `docs/superpowers/specs/2026-12-13-nix-flake-design.md`

## Global Constraints

- `homelab.domein` (str, standaard `"lab.barfu.nl"`) is de enige plek van het domein; niets anders hardcodet het.
- `homelab.tls.modus` ∈ `"achter-proxy"` (standaard) | `"acme-dns"`.
- Diensten luisteren op `127.0.0.1`; alleen Caddy (80, en 443 bij `acme-dns`) en SSH (22) staan open, plus wat een dienst expliciet in `lanPoorten` zet.
- Geheimen alleen via sops-nix (`geheimen/homelab.yaml`); nooit in de store als platte tekst.
- LLDAP-groepen: `homelab_admins`, `homelab_users`.
- VM: 6 vCPU (host), 24 GB RAM, 250 GB; IP/VMID alleen in `nixos/machines/homelab/default.nix`.
- Geen KVM op de werkplek: tests = `nix flake check`-evaluaties met asserties (`lib.runTests` / `assertions`).

## Review Focus

- Domein wijzigen moet alle vhosts, OIDC-redirects en Authelia-cookie-domein meenemen → check die met een tweede domein evalueert en geen `lab.barfu.nl` meer bevat (Task 3).
- Twee diensten met hetzelfde `sub` of dezelfde poort → harde evaluatiefout met naam van beide (Task 2).
- Een dienst uitzetten verwijdert vhost, OIDC-client, DB-aanmaak en back-uppad (Task 3/5).
- `achter-proxy`: Caddy moet `X-Forwarded-*` alleen van het gateway-IP vertrouwen, anders kan iedereen op het LAN de afzender vervalsen (Task 3).
- Eerste boot zonder host-sleutel in sops → diensten die geheimen nodig hebben falen; basis (ssh, netwerk) moet toch opkomen (Task 1, `sops.validateSopsFiles` + ssh niet afhankelijk van sops).

---

### Task 1: VM-machine + basis + sops

**Files:**
- Create: `nixos/basis.nix`, `nixos/machines/homelab/default.nix`, `nixos/machines/homelab/hardware.nix`, `.sops.yaml`, `geheimen/homelab.yaml`, `scripts/maak-vm.sh`
- Modify: `flake.nix` (input `sops-nix`, `nixosModules.basis`, `nixosConfigurations.homelab`, `packages.x86_64-linux.homelab-image`, checks)

**Interfaces:**
- Produces: `nixosModules.basis` (ssh alleen sleutel, nix flakes, tijdzone Europe/Amsterdam, gebruiker deck met wheel, qemu-guest-agent).
- Produces: `packages.x86_64-linux.homelab-image` via `system.build.images.proxmox` (VMA).
- Produces: `scripts/maak-vm.sh <vmid> <node> <storage>`: kopieert VMA, `qmrestore`, zet cores 6/cpu host/memory 24576/disk 250G/net0 bridge, start.

- [ ] **Step 1:** Check `checks.x86_64-linux.homelab-eval` = `toplevel.drvPath` als tekst → FAIL (bestaat nog niet).
- [ ] **Step 2:** Schrijf modules; `.sops.yaml` met alleen Patricks age-publieke sleutel (host volgt na eerste boot); `geheimen/homelab.yaml` versleuteld met dummywaarden.
- [ ] **Step 3:** `nix flake check` → PASS; `nix build .#homelab-image` → `.vma.zst` in `result/`.
- [ ] **Step 4:** `scripts/maak-vm.sh` met `shellcheck` schoon. Uitvoeren op Proxmox is een aparte, door Patrick goed te keuren stap.
- [ ] **Step 5:** Commit `feat: homelab-VM, basis en sops`.

### Task 2: Optie-boom `homelab.*` + botsingscontrole

**Files:**
- Create: `nixos/homelab/default.nix` (imports), `nixos/homelab/opties.nix`, `tests/opties.nix`

**Interfaces:**
- Produces opties:
  - `homelab.enable :: bool`, `homelab.domein :: str`, `homelab.tls.modus :: enum`, `homelab.tls.gatewayIp :: str`
  - `homelab.diensten :: attrsOf (submodule { enable :: bool; sub :: str; poort :: port; auth :: enum ["oidc" "forward" "geen"]; groep :: str = "homelab_users"; oidc.redirectPaden :: listOf str; db :: bool = false; paden :: listOf str = []; lanPoorten :: listOf port = []; tegel = { titel :: str; icoon :: str }; })`
  - `homelab.mail = { enable :: bool = false; host :: str; poort :: port = 587; van :: str = "noreply@${domein}"; }` (wachtwoord uit sops `mail/wachtwoord`)
  - `homelab.backup.repository :: str = "/var/backup/restic"`
  - afgeleid read-only: `homelab.actief :: attrsOf …` (alleen enable), `homelab.export.subdomeinen :: listOf str` (`"${sub}.${domein}"`).
- [ ] **Step 1:** `tests/opties.nix`: evalueer `lib.evalModules` met twee diensten met gelijke `sub` → verwacht `assertions` met beide namen in de melding; met gelijke `poort` idem; `export.subdomeinen` voor `{ git = { sub = "git"; }; }` met domein `x.nl` → `[ "git.x.nl" ]`.
- [ ] **Step 2:** Als check in flake → FAIL.
- [ ] **Step 3:** Implementeer opties + asserties.
- [ ] **Step 4:** `nix flake check` → PASS. Commit `feat: homelab-optieboom`.

### Task 3: Caddy-voordeur

**Files:** Create `nixos/homelab/caddy.nix`; Modify `tests/opties.nix`.

**Interfaces:** Consumes `homelab.actief`, `homelab.tls.*`. Produces per dienst `services.caddy.virtualHosts."http://${sub}.${domein}"` (achter-proxy) of `"${sub}.${domein}"` met DNS-01 (acme-dns, provider-token uit sops `caddy/dns-token`); auth `forward` → `forward_auth 127.0.0.1:9091 { uri /api/authz/forward-auth … }`.

- [ ] **Step 1:** Tests: (a) met domein `test.nl` bevat de gegenereerde Caddyfile geen `lab.barfu.nl`; (b) `achter-proxy` → `trusted_proxies static <gatewayIp>` aanwezig; (c) uitgezette dienst heeft geen vhost.
- [ ] **Step 2:** FAIL → implementeren → PASS. Commit `feat: caddy-voordeur`.

### Task 4: LLDAP + Authelia

**Files:** Create `nixos/homelab/lldap.nix`, `nixos/homelab/authelia.nix`.

**Interfaces:**
- LLDAP: `services.lldap`, sub `ldap` (admin-UI, auth `geen` maar alleen via LAN of `homelab_admins`), base DN afgeleid van domein (`dc=lab,dc=barfu,dc=nl`).
- Authelia: instantie `main`, sub `auth`, LDAP-backend → LLDAP, sessie-cookie-domein = `homelab.domein`, notifier filesystem (`/var/lib/authelia-main/meldingen.txt`), SMTP via `homelab.mail.*` als `homelab.mail.enable`. OIDC-clients gegenereerd uit `homelab.actief` met `auth = "oidc"`: `client_id = naam`, redirect `https://${sub}.${domein}${pad}`, secret-hash uit sops `authelia/oidc/<naam>`. Access-control: per dienst `domain: ${sub}.${domein}`, `subject: group:${groep}`, policy `two_factor`.
- Geheimen: `authelia/jwt`, `authelia/sessie`, `authelia/opslag`, `authelia/oidc-hmac`, `authelia/oidc-sleutel`, `lldap/jwt`, `lldap/admin`.

- [ ] **Step 1:** Tests: dienst `git` met `auth="oidc"` → client `git` met redirect `https://git.<domein>/user/oauth2/authelia/callback` wanneer dat pad is opgegeven; dienst uit → geen client; groep komt in access-control.
- [ ] **Step 2:** FAIL → implementeren → PASS. Commit `feat: lldap en authelia`.

### Task 5: PostgreSQL, restic, Glance, Gatus

**Files:** Create `nixos/homelab/postgres.nix`, `restic.nix`, `glance.nix`, `gatus.nix`.

**Interfaces:**
- Postgres: voor elke actieve dienst met `db = true` → `ensureDatabases = [naam]`, `ensureUsers = [{ name = naam; ensureDBOwnership = true; }]`.
- restic: `services.restic.backups.homelab` met `paths = concat paden ++ [ "/var/backup/postgresql" ]`, `services.postgresqlBackup` aan; doel `homelab.backup.repository` (standaard `/var/backup/restic`), wachtwoord uit sops.
- Glance: sub `start`, één pagina met tegel per actieve dienst. Gatus: sub `status`, één HTTP-check per actieve dienst.

- [ ] **Step 1:** Tests: dienst met `db=true` → database aanwezig; uitgezet → niet; restic-paden bevatten `paden`.
- [ ] **Step 2:** FAIL → implementeren → PASS.
- [ ] **Step 3:** Testdienst `whoami` (statisch `respond` via Caddy, auth `forward`) in `nixos/homelab/diensten/whoami.nix`, standaard uit, als rookproef voor de eerste boot.
- [ ] **Step 4:** Commit `feat: postgres, back-up, overzicht, status`.

### Task 6: Eerste uitrol (met Patrick)

- [ ] **Step 1:** Patrick keurt aanmaken van de VM goed; `scripts/maak-vm.sh` draaien.
- [ ] **Step 2:** Host-age-sleutel (`ssh-to-age`) in `.sops.yaml`, `sops updatekeys`, echte geheimen zetten, `nixos-rebuild switch --target-host`.
- [ ] **Step 3:** LLDAP: gebruiker `patrick` + groepen; Authelia 2FA registreren (code uit meldingen.txt).
- [ ] **Step 4:** Gateway-site + DNS `*.lab.barfu.nl` in de privé-homelab-repo; `whoami.lab.barfu.nl` vraagt Authelia-login → na login 200.
- [ ] **Step 5:** `docs/UITROL.md` bijwerken; commit + push.

---

Plan 3 (diensten: Forgejo, Miniflux, Paperless, BookStack, Tuwunel/Element, Calibre-Web, The Lounge, MediaMTX, Vaultwarden, Readeck, LiteLLM, Open WebUI, opencode/ori, code-server, Attic, Incus + HAOS) volgt zodra plan 2 draait: elke dienst is dan één module + één test.
