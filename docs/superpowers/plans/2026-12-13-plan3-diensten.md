# Plan 3: diensten op de homelab-VM

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** alle NixOS-diensten uit de spec draaien op de homelab-VM onder `<sub>.lab.barfu.nl`, elk met één module in `nixos/homelab/diensten/`, inlog via Authelia (OIDC of forward-auth), back-up, tegel en statuscheck automatisch.

**Architecture:** elke dienstmodule zet `homelab.diensten.<naam>` (datamodel uit plan 2) plus de `services.<x>`-config van nixpkgs, alleen actief als `config.homelab.diensten.<naam>.enable`. Standaard aan (`lib.mkDefault true`), uit te zetten per dienst. OIDC-client-secrets staan één keer in sops (`authelia/oidc/<naam>`); de dienst leest een kopie met `key =` en eigen eigenaar. Incus + HAOS → plan 4 (Incus-UI heeft eigen OIDC/cert-login: apart ontwerp).

**Tech Stack:** NixOS 26.05-modules: forgejo, gitea-actions-runner, miniflux, readeck, vaultwarden, calibre-web, thelounge, paperless, bookstack (+mariadb), matrix-tuwunel + element-web, mediamtx, litellm, open-webui, code-server, atticd; opencode (eigen systemd-unit, geen module in nixpkgs).

**Spec:** `docs/superpowers/specs/2026-12-13-nix-flake-design.md` (§ Diensten, § Calls, § "Naadloos")

## Global Constraints

- Domein alleen via `homelab.domein`; URL's als `https://${builtins.head d.hosts}`.
- Diensten luisteren op `127.0.0.1`; niet-HTTP alleen via `lanPoorten`/`lanUdpPoorten` (Forgejo-SSH 2222, MediaMTX 8554/1935, WebRTC-UDP 8189).
- Inlogniveau overal `homelab.auth.beleid`; groep standaard `homelab_users`, beheer-tools (`code`, `ide`, `llm`-UI) `homelab_admins`.
- Geheimen alleen via sops (`geheimen/homelab.yaml`), aangemaakt met `scripts/geheim.sh`; nooit in argv of de store.
- Matrix `server_name = homelab.domein` (lab.barfu.nl), `.well-known` op het kale domein, federatie uit.
- Poorten (vast, uniek): forgejo 3000, miniflux 8081, bookstack 8082, calibre-web 8083, readeck 8084, open-webui 8085, attic 8086, mediamtx 8889, vaultwarden 8222, thelounge 9000, paperless 28981, litellm 4000, opencode 4096, code-server 4444, tuwunel 6167, element 8981.
- Subs uit de spec: git, rss, papier, wiki, matrix, chat, boeken, irc, stream, kluis, lees, llm, ai, code, ide, cache.
- Na elke uitrol: hostlijst in `p2000coremp135/deploy/caddy/sites/70-homelab.caddy` = `homelab.export.subdomeinen`.

## Review Focus

- Dienst uitzetten (`homelab.diensten.x.enable = false`) moet ook `services.x.enable` uitzetten, niet alleen de vhost → test per module.
- OIDC: redirect-URI's moeten exact gelijk zijn aan wat de dienst stuurt (Forgejo `/user/oauth2/authelia/callback`, Miniflux `/oauth2/oidc/callback`, Paperless `/accounts/oidc/authelia/login/callback/`, BookStack `/oidc/callback`, Open WebUI `/oauth/oidc/callback`) → test per dienst.
- Vaultwarden staat zonder forward-auth open (clients); registratie moet dicht en `/admin` achter forward-auth (groep admins) → test.
- `.well-known/matrix/*` op het kale domein moet vóór de forward-auth komen, anders kunnen clients de server niet vinden → test op volgorde in de vhost.
- Een ontbrekend geheim (bv. OpenRouter-sleutel) mag LiteLLM niet laten crashen-loopen tot de VM onbruikbaar is; placeholder + uitleg in UITROL → bouwcheck + rookproef.

---

### Task 1: basis-uitbreidingen (caddyExtra, forwardPaden, geheim.sh)

**Files:** Modify `nixos/homelab/opties.nix`, `nixos/homelab/caddy.nix`, `nixos/homelab/authelia.nix` (comment over plain secrets); Create `scripts/geheim.sh`, `tests/diensten.nix`; Modify `tests/default.nix`, `tests/caddy.nix`.

**Interfaces:**
- Produces: `homelab.diensten.<n>.caddyExtra` (lines, default `""`, komt bovenaan de vhost, vóór forward-auth); `homelab.diensten.<n>.forwardPaden` (listOf str, default `[]`; leeg = hele host, anders forward-auth alleen op die padmatchers); `scripts/geheim.sh <pad> [bytes=32]` (zet `["a"]["b"]` alleen als het nog niet bestaat; waarde via stdin aan sops).

- [ ] Tests in `tests/caddy.nix`: `testCaddyExtraVoorAuth` (index van extra-regel < index van `forward_auth`), `testForwardPadenAlleenPad` (vhost bevat `@login path /admin*` en `forward_auth @login`).
- [ ] RED draaien: `nix build .#checks.x86_64-linux.homelab-tests` → faalt op ontbrekende optie.
- [ ] Implementeren; GREEN.
- [ ] `scripts/geheim.sh`: shellcheck schoon; tweede aanroep met zelfde pad wijzigt `geheimen/homelab.yaml` niet (`git diff --quiet`).
- [ ] Commit.

### Task 2: Forgejo + Actions-runner (`git`, oidc)

**Files:** Create `nixos/homelab/diensten/forgejo.nix`; Modify `nixos/homelab/default.nix` (imports), `tests/diensten.nix`.

- Dienst `forgejo`: sub git, poort 3000, auth oidc, db true, `oidc.redirectPaden = ["/user/oauth2/authelia/callback"]`, lanPoorten [2222], paden ["/var/lib/forgejo"].
- `services.forgejo`: postgres via socket, `server.ROOT_URL = https://git.<domein>/`, `HTTP_ADDR 127.0.0.1`, ingebouwde SSH op 2222, `service.DISABLE_REGISTRATION = true` + `ALLOW_ONLY_EXTERNAL_REGISTRATION = true`, `oauth2_client.ENABLE_AUTO_REGISTRATION = true`, `USERNAME = preferred_username`.
- Oneshot `forgejo-oidc` (na forgejo): `forgejo admin auth add-oauth`/`update-oauth` naam `authelia`, discovery `https://auth.<domein>/.well-known/openid-configuration`, secret uit bestand; idempotent.
- Runner `gitea-actions-runner.instances.homelab`: labels `nixos:host`, url `http://127.0.0.1:3000`, tokenFile gemaakt door oneshot `forgejo-runner-token` (`forgejo actions generate-runner-token` → `TOKEN=…` in `/run/forgejo-runner/token`).
- [ ] Tests: `testForgejoRootUrl` (= `https://git.test.nl/`), `testForgejoUitIsUit` (enable=false → `services.forgejo.enable == false`), `testForgejoSshLan` (2222 in firewall).
- [ ] RED, implement, GREEN, `nix build .#checks.x86_64-linux.homelab-bouw`, commit.

### Task 3: lichte diensten: Miniflux, Readeck, Vaultwarden, Calibre-Web, The Lounge

**Files:** Create `nixos/homelab/diensten/{miniflux,readeck,vaultwarden,calibre-web,thelounge}.nix`; Modify imports, tests.

- Miniflux: `rss`, oidc (`OAUTH2_PROVIDER=oidc`, `OAUTH2_USER_CREATION=1`, redirect `/oauth2/oidc/callback`), db via module (`createDatabaseLocally`) + `db = true` (zelfde naam `miniflux`, voor de dump).
- Readeck: `lees`, forward + eigen account (eerste gebruiker via `readeck user`; UITROL), `settings.server.port = 8084`, secret_key uit sops via environmentFile.
- Vaultwarden: `kluis`, auth geen + `forwardPaden = ["/admin*"]` met groep homelab_admins, `SIGNUPS_ALLOWED=false`, `INVITATIONS_ALLOWED=true`, `ADMIN_TOKEN` via environmentFile, `DOMAIN=https://kluis.<domein>`, sqlite, `backupDir` niet nodig (restic pakt `/var/lib/vaultwarden`).
- Calibre-Web: `boeken`, forward, `options.reverseProxyAuth = { enable = true; header = "Remote-User"; }`, bibliotheek leeg (later in UI).
- The Lounge: `irc`, forward + eigen login (`private = true`; gebruiker via `thelounge add`; UITROL).
- [ ] Tests: `testMinifluxOidcRedirect`, `testVaultwardenRegistratieDicht`, `testVaultwardenAdminAchterLogin` (vhost bevat `forward_auth @login`), `testCalibreHeaderLogin`, een `Uit`-test per dienst.
- [ ] RED, implement, GREEN, bouwcheck, commit.

### Task 4: Paperless-ngx (`papier`, oidc) + BookStack (`wiki`, oidc)

- Paperless: db postgres (`database.createLocally`), `PAPERLESS_URL`, `PAPERLESS_APPS = allauth.socialaccount.providers.openid_connect`, `PAPERLESS_SOCIALACCOUNT_PROVIDERS` (JSON met client-secret) via environmentFile uit sops-template, `PAPERLESS_DISABLE_REGULAR_LOGIN=true`, redirect `/accounts/oidc/authelia/login/callback/`.
- BookStack: MariaDB (`database.createLocally`), nginx alleen op `127.0.0.1:8082`, `AUTH_METHOD=oidc`, `OIDC_ISSUER=https://auth.<domein>`, `OIDC_ISSUER_DISCOVER=true`, redirect `/oidc/callback`, appKey uit sops; `services.mysqlBackup` → `/var/backup/mysql` in restic.
- [ ] Tests: redirects, `testBookstackNginxAlleenLokaal` (listen-adres 127.0.0.1), `testMysqlDumpInBackup`.
- [ ] RED, implement, GREEN, bouwcheck, commit.

### Task 5: Tuwunel (`matrix`) + Element (`chat`)

- Tuwunel: `server_name = homelab.domein`, `address = ["127.0.0.1"]`, port 6167, `allow_federation = false`, `allow_registration = true` + `registration_token_file` uit sops; auth geen.
- `.well-known/matrix/client` en `/server` als `caddyExtra` op dienst `start` (kaal domein) met `respond` JSON + CORS-header.
- Element: Caddy-intern `:8981` (bind 127.0.0.1) `file_server` op `pkgs.element-web.override { conf = { default_server_config."m.homeserver".base_url = "https://matrix.<domein>"; }; }`, auth geen.
- [ ] Tests: `testWellKnownVoorAuth`, `testTuwunelGeenFederatie`, `testElementWijstNaarMatrix`.
- [ ] RED, implement, GREEN, bouwcheck, commit.

### Task 6: MediaMTX (`stream`)

- WebRTC/HLS-viewer op 8889 achter forward; RTSP 8554 + RTMP 1935 TCP en 8189 UDP op LAN; publiceren alleen vanaf LAN (`authInternalUsers` publish voor ip `10.0.0.0/8`, read voor iedereen achter de login).
- [ ] Tests: poorten in firewall, `testMediamtxWebrtcLokaal`.
- [ ] RED, implement, GREEN, bouwcheck, commit.

### Task 7: LiteLLM (`llm`) + Open WebUI (`ai`, oidc)

- LiteLLM: poort 4000, auth geen (API met sleutel), `forwardPaden = ["/ui*"]` groep admins; `LITELLM_MASTER_KEY` en `OPENROUTER_API_KEY` via environmentFile (sops; OpenRouter-sleutel = placeholder `nog-invullen` tot Patrick hem levert); modellen `openrouter/*` wildcard.
- Open WebUI: poort 8085, OIDC (`ENABLE_OAUTH_SIGNUP`, `OPENID_PROVIDER_URL`, redirect `/oauth/oidc/callback`), `ENABLE_LOGIN_FORM=false`, `OPENAI_API_BASE_URL=http://127.0.0.1:4000/v1` + master key.
- [ ] Tests: `testOpenWebuiPraatMetLitellm`, `testOpenWebuiOidcRedirect`, `testLitellmUiAchterLogin`.
- [ ] RED, implement, GREEN, bouwcheck, commit.

### Task 8: opencode (`code`), code-server (`ide`), Attic (`cache`)

- Gebruiker `ontwikkel` (normale gebruiker, home `/home/ontwikkel`, dev-pakketten uit `pakketten/dev.nix` in zijn PATH).
- opencode: systemd-unit `opencode serve --hostname 127.0.0.1 --port 4096` als `ontwikkel`, forward groep admins. ori: niet verpakt (geen publieke bron) → overslaan, staat in Rulings.
- code-server: `auth = "none"`, host 127.0.0.1, poort 4444, user `ontwikkel`, forward groep admins.
- Attic: `atticd` poort 8086, auth geen (token-API), `ATTIC_SERVER_TOKEN_RS256_SECRET_BASE64` uit sops, opslag lokaal `/var/lib/atticd`.
- [ ] Tests: `testCodeAlleenAdmins` (groep), `testCodeServerZonderEigenWachtwoord`, `testAtticLokaal`.
- [ ] RED, implement, GREEN, bouwcheck, commit.

### Task 9: geheimen, uitrol, gateway, rookproef

- [ ] Alle nieuwe geheimen met `scripts/geheim.sh` (oidc per dienst, app-keys, tokens); `nix flake check` groen.
- [ ] `nixos-rebuild switch --target-host root@<vm-adres>`; `systemctl --failed` leeg.
- [ ] Hostlijst `70-homelab.caddy` bijwerken + uitrollen op de publieke gateway (alleen dat bestand).
- [ ] Rookproef per dienst: `curl https://<sub>.lab.barfu.nl` → 302 naar auth (forward/oidc-login) of 200 (geen); Glance toont alle tegels; Gatus alles groen.
- [ ] `docs/UITROL.md`: eerste-gebruiker-stappen voor Readeck, The Lounge, Vaultwarden-uitnodiging, Tuwunel-registratietoken, OpenRouter-sleutel.
- [ ] Commit + push.
