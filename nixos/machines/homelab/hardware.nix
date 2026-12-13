# Proxmox-VM: image, bootloader en bestandssysteem komen uit de proxmox-image-module van nixpkgs.
# Zelfde config voor het image (nix build .#homelab-image) als voor latere nixos-rebuilds.
{ modulesPath, ... }:
{
  imports = [ (modulesPath + "/virtualisation/proxmox-image.nix") ];

  proxmox = {
    qemuConf = {
      name = "homelab";
      cores = 6;
      memory = 24576;
      net0 = "virtio=00:00:00:00:00:00,bridge=vmbr0,firewall=0";
      agent = true;
    };
    # Geneste virtualisatie voor de Incus-VM's (HAOS).
    qemuExtraConf.cpu = "host";
  };

  services.qemuGuest.enable = true;
}
