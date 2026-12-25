# Uitrol van de homelab-VM

Alles vanaf de werkplek (of elke machine met Nix en `~/.ssh/id_ed25519`).

## 1. VM aanmaken en installeren

```sh
scripts/maak-vm.sh <vmid> root@<proxmox-host> <storage> 250
```

Het script:
1. bouwt de installatie-ISO (`.#installer-iso`, met sshd, de sleutel en het eind-IP uit
   `nixos/machines/homelab/netwerk.nix`) en zet hem op de Proxmox-host;
2. maakt de VM (q35, 6 vCPU type host, 24 GB, 250 GB virtio, geneste virtualisatie) en start hem;
3. installeert met `nixos-anywhere --flake .#homelab` (schijfindeling: `schijf.nix`, disko);
4. haalt de ISO los.

Bij de eerste start ontbreekt de host-sleutel nog in sops: diensten met geheimen (LLDAP, Authelia,
restic) starten dan niet. SSH en netwerk werken wel.

## 2. Host-sleutel toevoegen aan sops

```sh
ssh-keyscan -t ed25519 <vm-adres> | nix run nixpkgs#ssh-to-age
# zet de age1…-sleutel in .sops.yaml onder keys (&homelab) en in de creation_rule
nix run nixpkgs#sops -- updatekeys geheimen/homelab.yaml
git commit -am "sops: host-sleutel homelab" && git push
nixos-rebuild switch --flake .#homelab --target-host root@<vm-adres>
```

LLDAP herstart zichzelf bij fouten en de diensten hebben `restartUnits` op hun geheimen; komt er toch iets
niet terug: `ssh root@<vm-adres> systemctl restart lldap lldap-inrichten authelia-main`.

## 3. Eerste inlog

- LLDAP-admin-wachtwoord: `nix run nixpkgs#sops -- -d --extract '["lldap"]["admin"]' geheimen/homelab.yaml`
  (wijzigen: `sops set geheimen/homelab.yaml '["lldap"]["admin"]' '"nieuw"'` + uitrollen; in de UI wijzigen
  wordt bij de volgende herstart teruggezet).
- `lldap-inrichten` maakt de groepen `homelab_admins`, `homelab_users` en de bind-gebruiker `authelia` aan,
  en houdt `admin` er buiten: admin kan niet via internet inloggen.
- Maak via `ssh -L 17170:127.0.0.1:17170 root@<vm-adres>` → http://localhost:17170 (als admin) de gebruiker
  `<gebruiker>` in beide groepen; daarna beheer je als `<gebruiker>` via https://lldap.lab.barfu.nl.
- Wachtwoord vergeten/resetten gaat via de LLDAP-UI (Authelia's reset staat uit: de bind-gebruiker is alleen-lezen).
- Inlogniveau: `homelab.auth.beleid` (VM: alleen wachtwoord). Bij two_factor: de bevestigingscode voor 2FA staat (zolang mail uit staat) in
  `/var/lib/authelia-main/meldingen.txt` op de VM.

## 4. Bereikbaar maken (gateway)

- DNS: `*.lab.barfu.nl` → de publieke gateway (de bestaande wildcard dekt dit al).
- Gateway-Caddy: per subdomein uit `nix eval .#nixosConfigurations.homelab.config.homelab.export.subdomeinen`
  een pass-through-site naar `<vm-adres>:80` (geen extra login op de gateway; Authelia beslist).
- Rookproef: zet `homelab.diensten.whoami.enable = true;` → `https://whoami.lab.barfu.nl` vraagt
  Authelia-login en toont daarna je gebruikersnaam en groepen.

- Verzamelsite (Glance): https://lab.barfu.nl = https://dashboard.lab.barfu.nl = https://start.lab.barfu.nl;
  diensten komen er vanzelf op, eigen links en GitHub-projecten via `homelab.overzicht.{links,projecten}`.

## 5. Diensten: eerste keer

Alles met OIDC maakt je account bij de eerste login via Authelia (homelab_admins = beheerder):
Forgejo (git), Miniflux (rss), Paperless (papier), BookStack (wiki), Open WebUI (ai).
Geheimen lezen: `nix run nixpkgs#sops -- -d --extract '["pad"]["naam"]' geheimen/homelab.yaml`.

| Dienst | Eenmalig |
|---|---|
| Paperless | beheerrechten: `ssh root@<vm-adres> paperless-manage shell -c "from django.contrib.auth.models import User; User.objects.filter(username='<gebruiker>').update(is_superuser=True, is_staff=True)"` (na je eerste login) |
| Readeck (lees) | eerste bezoek: Readeck vraagt zelf om het eerste (beheer)account |
| The Lounge (irc) | `ssh root@<vm-adres> thelounge add <gebruiker>` |
| Calibre-Web (boeken) | eerst inloggen als `admin`/`admin123` via `ssh -L 8083:127.0.0.1:8083`, wachtwoord wijzigen, gebruiker `<gebruiker>` aanmaken (zelfde naam als Authelia), bibliotheek `/var/lib/calibre-bibliotheek` |
| Vaultwarden (kluis) | https://kluis.lab.barfu.nl/admin (Authelia + token `vaultwarden/admin`) → gebruiker uitnodigen → met dat mailadres registreren |
| Matrix (chat) | registreren in Element met token `tuwunel/registratie`; eerste gebruiker wordt server-admin |
| LiteLLM (llm) | OpenRouter-sleutel: `printf '"sk-or-…"' \| nix run nixpkgs#sops -- set --value-stdin geheimen/homelab.yaml '["litellm"]["openrouter"]'` + uitrollen; API-sleutel voor clients = `sk-` + `litellm/master` |
| MediaMTX (stream) | publiceren (LAN): `rtmp://<vm-adres>:1935/<naam>?user=publiceer&pass=<mediamtx/publiceer>`; kijken: https://stream.lab.barfu.nl/<naam> |
| Attic (cache) | `ssh root@<vm-adres> atticd-atticadm make-token --sub <gebruiker> --validity 1y --pull '*' --push '*' --create-cache '*'` → `attic login lab https://cache.lab.barfu.nl <token>` |
| Incus (incus) | https://incus.lab.barfu.nl → "Login with SSO" (Authelia, alleen homelab_admins); CLI op de VM: `incus list` |
| Home Assistant (ha) | https://ha.lab.barfu.nl → onboarding (eigenaar-account aanmaken). `haos-proxy` zet `trusted_proxies` (10.200.0.1) zelf; tot de eerste download klaar is (±20 min) geeft HA een 400. Back-ups: Instellingen → Systeem → Opslag → Netwerkopslag toevoegen: NFS, server `10.200.0.1`, pad `/var/lib/haos-backup`, gebruik "Back-up"; daarna als standaardlocatie voor automatische back-ups kiezen |
| Forgejo-runner | draait al (labels `ubuntu-latest`, `nixos`; jobs in podman-containers) |

Nieuwe dienst aangezet → hostlijst in de gateway-site (`70-homelab.caddy`, privé-repo) bijwerken:
`nix eval --raw .#nixosConfigurations.homelab.config.homelab.export.subdomeinen --apply 'l: builtins.concatStringsSep ", " l'`.
Dienst uitzetten: `homelab.diensten.<naam>.enable = false;` (alles uit: `homelab.standaardDiensten = false;`).

## Later wijzigen

`nixos-rebuild switch --flake github:phendriksnl/nix#homelab --target-host root@<vm-adres>`
