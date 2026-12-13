# Home Assistant OS (ha.<domein>): volledige HAOS als VM in Incus (2 vCPU, 4 GiB, 32 GiB), vast IP 10.200.0.10
# op incusbr0; Caddy proxyt naar :8123. HA heeft een eigen login (ook voor de apps), dus geen Authelia ervoor.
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
        poort = 8123;
        auth = "geen";
        tegel = { titel = "Home Assistant"; icoon = "si:homeassistant"; };
      };
    }
    (lib.mkIf (cfg.enable && d.enable) {
      assertions = [{ assertion = cfg.diensten.incus.enable; message = "homelab: ha (HAOS) heeft incus nodig."; }];
      systemd.services.haos-inrichten = {
        description = "Home Assistant OS-VM in Incus aanmaken (eenmalig)";
        after = [ "incus.service" "incus-preseed.service" ];
        requires = [ "incus.service" ];
        wants = [ "incus-preseed.service" ];
        wantedBy = [ "multi-user.target" ];
        path = [ config.virtualisation.incus.package pkgs.xz pkgs.qemu-utils pkgs.coreutils ];
        serviceConfig = { Type = "oneshot"; RemainAfterExit = true; TimeoutStartSec = "30min"; };
        script = ''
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
