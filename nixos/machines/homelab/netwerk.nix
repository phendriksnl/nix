# Vast adres van de homelab-VM; ook gebruikt door de installatie-ISO, zodat nixos-anywhere
# meteen het eindadres kan gebruiken (geen DHCP nodig).
{
  networking.useDHCP = false;
  networking.useNetworkd = true;
  systemd.network.networks."10-lan" = {
    matchConfig.Name = "en*";
    address = [ "10.10.20.150/24" ];
    gateway = [ "10.10.20.10" ];
    dns = [ "10.10.20.10" ];
  };
}
