# Uitrol van de homelab-VM

Alles vanaf de werkplek (of elke machine met Nix en `~/.ssh/id_ed25519`).

## 1. VM aanmaken en installeren

```sh
scripts/maak-vm.sh 150 root@<proxmox-host> <storage> 250
```

Het script:
1. bouwt de installatie-ISO (`.#installer-iso`, met sshd, de sleutel en het eind-IP uit
   `nixos/machines/homelab/netwerk.nix`) en zet hem op de Proxmox-host;
2. maakt VM 150 (q35, 6 vCPU type host, 24 GB, 250 GB virtio, geneste virtualisatie) en start hem;
3. installeert met `nixos-anywhere --flake .#homelab` (schijfindeling: `schijf.nix`, disko);
4. haalt de ISO los.

Bij de eerste start ontbreekt de host-sleutel nog in sops: diensten met geheimen (LLDAP, Authelia,
restic) starten dan niet. SSH en netwerk werken wel.

## 2. Host-sleutel toevoegen aan sops

```sh
ssh-keyscan -t ed25519 10.10.20.150 | nix run nixpkgs#ssh-to-age
# zet de age1…-sleutel in .sops.yaml onder keys (&homelab) en in de creation_rule
nix run nixpkgs#sops -- updatekeys geheimen/homelab.yaml
git commit -am "sops: host-sleutel homelab" && git push
nixos-rebuild switch --flake .#homelab --target-host root@10.10.20.150
```

LLDAP herstart zichzelf bij fouten en de diensten hebben `restartUnits` op hun geheimen; komt er toch iets
niet terug: `ssh root@10.10.20.150 systemctl restart lldap lldap-inrichten authelia-main`.

## 3. Eerste inlog

- LLDAP-admin-wachtwoord: `nix run nixpkgs#sops -- -d --extract '["lldap"]["admin"]' geheimen/homelab.yaml`
  (wijzigen: `sops set geheimen/homelab.yaml '["lldap"]["admin"]' '"nieuw"'` + uitrollen; in de UI wijzigen
  wordt bij de volgende herstart teruggezet).
- `lldap-inrichten` maakt de groepen `homelab_admins`, `homelab_users` en de bind-gebruiker `authelia` aan,
  en houdt `admin` er buiten: admin kan niet via internet inloggen.
- Maak via `ssh -L 17170:127.0.0.1:17170 root@10.10.20.150` → http://localhost:17170 (als admin) de gebruiker
  `patrick` in beide groepen; daarna beheer je als patrick via https://lldap.lab.barfu.nl.
- Wachtwoord vergeten/resetten gaat via de LLDAP-UI (Authelia's reset staat uit: de bind-gebruiker is alleen-lezen).
- Inlogniveau: `homelab.auth.beleid` (VM: alleen wachtwoord). Bij two_factor: de bevestigingscode voor 2FA staat (zolang mail uit staat) in
  `/var/lib/authelia-main/meldingen.txt` op de VM.

## 4. Bereikbaar maken (gateway)

- DNS: `*.lab.barfu.nl` → de publieke gateway (de bestaande wildcard dekt dit al).
- Gateway-Caddy: per subdomein uit `nix eval .#nixosConfigurations.homelab.config.homelab.export.subdomeinen`
  een pass-through-site naar `10.10.20.150:80` (geen extra login op de gateway; Authelia beslist).
- Rookproef: zet `homelab.diensten.whoami.enable = true;` → `https://whoami.lab.barfu.nl` vraagt
  Authelia-login en toont daarna je gebruikersnaam en groepen.

- Verzamelsite (Glance): https://lab.barfu.nl = https://dashboard.lab.barfu.nl = https://start.lab.barfu.nl;
  diensten komen er vanzelf op, eigen links en GitHub-projecten via `homelab.overzicht.{links,projecten}`.

## Later wijzigen

`nixos-rebuild switch --flake github:phendriksnl/nix#homelab --target-host root@10.10.20.150`
