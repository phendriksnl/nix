# Plan 4: Incus + web-UI en Home Assistant OS

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Incus draait op de homelab-VM met de web-UI op `incus.<domein>` (login via Authelia-OIDC, alleen homelab_admins) en een volledige HAOS-VM in Incus, bereikbaar op `ha.<domein>`.

**Architecture:** Incus (NixOS-module, preseed: bridge `incusbr0` 10.200.0.1/24, opslag `dir` op de VM-schijf). Incus luistert alleen op `127.0.0.1:8443` (TLS, eigen cert); Caddy proxyt daarheen via een nieuwe dienstoptie `upstreamTls`. HAOS: versie + hash vast in de flake (`fetchurl`), oneshot `haos-inrichten` maakt de VM alleen als hij ontbreekt (raw-schijf uit de qcow2), vast IP 10.200.0.10 via de bridge; Caddy proxyt `ha.<domein>` → 10.200.0.10:8123. Nested KVM is aanwezig (Proxmox nested=Y, /dev/kvm in de VM).

**Tech Stack:** NixOS 26.05 `virtualisation.incus` (7.7, met `ui.enable`), nftables, Authelia OIDC, HAOS qcow2.

**Spec:** `docs/superpowers/specs/2026-12-13-nix-flake-design.md` (§ Incus, § Diensten: Incus + web-UI, Home Assistant OS)

## Global Constraints

- Incus eist nftables: `networking.nftables.enable = true`; alle eigen iptables-regels (alleenCaddy) gaan naar een eigen nftables-tabel.
- Incus-API alleen op 127.0.0.1; geen open poort 8443.
- HAOS-versie en sha256 staan in de flake; updates doet HAOS daarna zelf.
- HA vertrouwt X-Forwarded-For alleen van de bridge-gateway 10.200.0.1 (handmatige stap in HAOS, docs/UITROL.md).
- Bestaande data/instances worden nooit opnieuw aangemaakt of overschreven (idempotent).

## Review Focus

- alleenCaddy moet na de overstap naar nftables nog steeds werken (en na reboot) → test op de gegenereerde nftables-regels + live check.
- Een OIDC-gebruiker in Incus is volledig beheerder → Authelia-policy moet alleen homelab_admins toelaten (test).
- `haos-inrichten` bij tweede run: niets doen (test via script-inhoud + live dubbele start).
- Podman (Forgejo-runner) en Incus delen nftables: runner-jobs moeten blijven werken.
- Restic: Incus-opslag (`/var/lib/incus`) niet live meenemen (VM-schijf van 32 GB per nacht); HAOS maakt eigen back-ups → bewust uitgesloten, gedocumenteerd.

---

### Task 1: nftables + alleenCaddy-overstap

- [ ] Tests: `testNftables` (`networking.nftables.enable == true`), `testAlleenCaddyNft` (tabel `homelab-lo` bevat `tcp dport 4444 meta skuid != "caddy" reject with tcp reset` voor 4096/4444/8083), oude iptables-tests vervangen.
- [ ] RED, implement (`networking.nftables.tables.homelab-lo`, family inet, chain output hook output, `oifname "lo"`), GREEN, uitrollen, live: direct 4444 geweigerd, via Caddy 302, runner-job-netwerk werkt (podman), commit.

### Task 2: Incus + UI (`incus`, oidc)

- Dienst `incus`: sub incus, poort 8443, `upstreamTls = true`, auth oidc, groep homelab_admins, redirect `/oidc/callback`.
- Nieuwe optie `homelab.diensten.<n>.upstreamTls` (bool): `reverse_proxy https://…` met `tls_insecure_skip_verify` (alleen loopback).
- Preseed: `config."core.https_address" = "127.0.0.1:8443"`, `oidc.issuer`, `oidc.client.id = "incus"`, `oidc.client.secret` (sops, via oneshot `incus config set`, niet in de store), netwerk incusbr0 10.200.0.1/24 nat, pool `default` dir, profiel default.
- [ ] Tests: `testIncusAlleenLokaal`, `testIncusOidcRedirect`, `testIncusAlleenAdmins`, `testUpstreamTls`.
- [ ] RED, implement, GREEN, bouwcheck, uitrollen, live: `incus.lab…/ui/` → OIDC-redirect naar Authelia, commit.

### Task 3: HAOS-VM (`ha`)

- Dienst `ha`: sub ha, upstream 10.200.0.10, poort 8123, auth geen (HA eigen login + apps), tegel Home Assistant.
- `haos-inrichten` oneshot (na incus-preseed): bestaat `haos` → klaar. Anders `incus init --empty --vm haos -c security.secureboot=false -c limits.cpu=2 -c limits.memory=4GiB`, root-disk 32GiB, eth0 `ipv4.address=10.200.0.10`, qcow2 → raw op de root-disk, `incus start haos`.
- [ ] Tests: `testHaosVersieVast` (fetchurl met hash), `testHaUpstream`, `testHaosIdempotent` (script stopt als `incus info haos` slaagt).
- [ ] RED, implement, GREEN, bouwcheck, uitrollen, live: VM draait, `curl 10.200.0.10:8123` → 200 (na eerste boot), gateway-hostlijst bijwerken, UITROL-stap trusted_proxies, commit + push.
