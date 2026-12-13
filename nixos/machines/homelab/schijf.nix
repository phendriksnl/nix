# disko: GPT met BIOS-boot-partitie, /boot en ext4-root over de rest. Groeit mee als de schijf groter wordt.
{
  disko.devices.disk.hoofd = {
    type = "disk";
    device = "/dev/vda";
    content = {
      type = "gpt";
      partitions = {
        bios = { size = "1M"; type = "EF02"; };
        boot = {
          size = "1G";
          content = { type = "filesystem"; format = "ext4"; mountpoint = "/boot"; };
        };
        root = {
          size = "100%";
          content = { type = "filesystem"; format = "ext4"; mountpoint = "/"; };
        };
      };
    };
  };
}
