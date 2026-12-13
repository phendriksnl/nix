# Home Assistant OS (ha.<domein>): volledige HAOS als VM in Incus (2 vCPU, 4 GiB, 32 GiB), vast IP 10.200.0.10
# op incusbr0; Caddy proxyt naar :80. HA heeft een eigen login (ook voor de apps), dus geen Authelia ervoor.
# HAOS werkt zichzelf bij; deze versie is alleen de eerste installatie. Eenmalig in HA: trusted_proxies
# (docs/UITROL.md). haos-inrichten maakt de VM alleen als hij nog nooit compleet is aangemaakt.
{ config, lib, pkgs, ... }:
let
  cfg = config.homelab;
  d = cfg.diensten.ha;
  versie = "18.4";
  image = pkgs.fetchurl {
    url = "https://github.com/home-assistant/operating-system/releases/download/${versie}/haos_ova-${versie}.qcow2.xz";
    hash = "sha256-dW7EhbGxUwmcpT6Ipe69Y6gB1Wt5Gv5cbWPvlKNdwC0=";
  };
  vlag = "/var/lib/incus/haos-ingericht";
  schijf = "/var/lib/incus/storage-pools/default/virtual-machines/haos/root.img";
in
{
  config = lib.mkMerge [
    {
      homelab.diensten.ha = {
        enable = lib.mkDefault (cfg.standaardDiensten && cfg.diensten.incus.enable);
        sub = "ha";
        upstream = "10.200.0.10";
        poort = 80; # HAOS 2026.12+: HA op :80, :8123 is alleen een redirect
        auth = "geen";
        alleenCaddy = true; # alleen Caddy mag de VM bereiken (niet runner-jobs of andere processen)
        paden = [ "/var/lib/haos-backup" ];
        tegel = { titel = "Home Assistant"; icoon = "si:homeassistant"; };
      };
    }
    (lib.mkIf (cfg.enable && d.enable) {
      assertions = [{ assertion = cfg.diensten.incus.enable; message = "homelab: ha (HAOS) heeft incus nodig."; }];
      # Back-ups van HA naar de host (NFS, alleen voor de HAOS-VM); restic neemt de map mee.
      # In HA: Instellingen → Systeem → Opslag → netwerkopslag (NFS 10.200.0.1:/var/lib/haos-backup, gebruik: back-up).
      services.nfs.server = {
        enable = true;
        exports = "/var/lib/haos-backup ${d.upstream}(rw,sync,no_subtree_check,all_squash,anonuid=65534,anongid=65534)\n";
      };
      networking.firewall.interfaces.incusbr0.allowedTCPPorts = [ 2049 ];
      systemd.tmpfiles.rules = [ "d /var/lib/haos-backup 0750 nobody nogroup -" ];

      # HA achter Caddy: X-Forwarded-For alleen van de bridge-host (10.200.0.1) vertrouwen. HA 2026.12+ bewaart de
      # http-instellingen in .storage/http (YAML wordt eenmalig gemigreerd en daarna genegeerd); staat het er al, dan niets.
      systemd.services.haos-proxy = {
        description = "Home Assistant: Caddy als vertrouwde proxy instellen";
        after = [ "haos-inrichten.service" ];
        requires = [ "haos-inrichten.service" ];
        wantedBy = [ "multi-user.target" ];
        path = [ config.virtualisation.incus.package pkgs.coreutils pkgs.jq ];
        serviceConfig = { Type = "oneshot"; RemainAfterExit = true; TimeoutStartSec = "45min"; };
        script = ''
          bestand=/mnt/data/supervisor/homeassistant/.storage/http
          # Eerste boot: HA Core maakt het bestand pas na het downloaden aan.
          for _ in $(seq 1 160); do incus exec haos -- test -s "$bestand" && break; sleep 15; done
          incus exec haos -- cat "$bestand" | jq -e 'select(.data.stable.use_x_forwarded_for == true)' >/dev/null && exit 0
          incus exec haos -- ha core stop
          nieuw=$(incus exec haos -- cat "$bestand" \
            | jq '.data.stable.use_x_forwarded_for = true | .data.stable.trusted_proxies = ["10.200.0.1"]')
          printf '%s\n' "$nieuw" | incus exec haos -- sh -c "cat > $bestand"
          incus exec haos -- ha core start
        '';
      };

      systemd.services.haos-inrichten = {
        description = "Home Assistant OS-VM in Incus aanmaken (eenmalig)";
        after = [ "incus.service" "incus-preseed.service" ];
        requires = [ "incus.service" ];
        wants = [ "incus-preseed.service" ];
        wantedBy = [ "multi-user.target" ];
        path = [ config.virtualisation.incus.package pkgs.xz pkgs.qemu-utils pkgs.coreutils ];
        serviceConfig = { Type = "oneshot"; RemainAfterExit = true; TimeoutStartSec = "30min"; };
        script = ''
          incus info haos >/dev/null 2>&1 && incus config device set haos eth0 security.ipv4_filtering=true security.mac_filtering=true
          [ -e ${vlag} ] && exit 0
          # Half aangemaakt (vorige poging afgebroken)? Opnieuw beginnen.
          incus info haos >/dev/null 2>&1 && incus delete --force haos
          incus init --empty --vm haos \
            -c security.secureboot=false -c limits.cpu=2 -c limits.memory=4GiB -c boot.autostart=true \
            -d root,size=32GiB
          incus config device override haos eth0 ipv4.address=${d.upstream}
          tmp=$(mktemp -d /var/lib/incus/haos-tmp.XXXX)
          xz -dc ${image} > "$tmp/haos.qcow2"
          qemu-img convert -f qcow2 -O raw "$tmp/haos.qcow2" ${schijf}
          [ "$(stat -c %s ${schijf})" -ge 34359738368 ] || truncate -s 32G ${schijf}
          rm -rf "$tmp"
          incus start haos
          touch ${vlag}
        '';
      };
    })
  ];
}
