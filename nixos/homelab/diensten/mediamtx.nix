# MediaMTX (stream.<domein>): kijken via HLS achter de login. RTSP 8554, RTMP 1935 en WebRTC (8889 + UDP 8189)
# alleen op het LAN. Publiceren alleen als gebruiker "publiceer" met wachtwoord uit sops (mediamtx/publiceer),
# bv. rtmp://<vm>:1935/naam?user=publiceer&pass=…; anoniem kijken alleen vanaf het LAN (10.10.0.0/16) en localhost. (projecten-check: ok)
{ config, lib, ... }:
let
  cfg = config.homelab;
  d = cfg.diensten.mediamtx;
  acties = map (action: { inherit action; });
in
{
  config = lib.mkMerge [
    {
      homelab.diensten.mediamtx = {
        enable = lib.mkDefault cfg.standaardDiensten;
        sub = "stream";
        poort = 8888;
        lanPoorten = [ 8554 1935 8889 ];
        lanUdpPoorten = [ 8189 ];
        tegel = { titel = "Stream"; icoon = "si:obsstudio"; };
      };
    }
    (lib.mkIf (cfg.enable && d.enable) {
      sops.secrets."mediamtx/publiceer" = { };
      sops.templates."mediamtx.env" = {
        content = "MTX_AUTHINTERNALUSERS_0_PASS=${config.sops.placeholder."mediamtx/publiceer"}\n";
        restartUnits = [ "mediamtx.service" ];
      };
      systemd.services.mediamtx.serviceConfig.EnvironmentFile = [ config.sops.templates."mediamtx.env".path ];
      services.mediamtx = {
        enable = true;
        settings = {
          api = false;
          metrics = false;
          pprof = false;
          playback = false;
          hlsAddress = "127.0.0.1:${toString d.poort}";
          rtspAddress = ":8554";
          rtmpAddress = ":1935";
          webrtcAddress = ":8889";
          webrtcLocalUDPAddress = ":8189";
          srt = false;
          authMethod = "internal";
          authInternalUsers = [
            # Wachtwoord via MTX_AUTHINTERNALUSERS_0_PASS (EnvironmentFile), niet in de store.
            { user = "publiceer"; pass = ""; ips = [ ]; permissions = acties [ "publish" "read" "playback" ]; }
            { user = "any"; pass = ""; ips = [ "10.10.0.0/16" "127.0.0.1/32" ]; permissions = acties [ "read" "playback" ]; }  # projecten-check: ok (bewuste config, zie CLAUDE.md)
          ];
          paths.all_others = { };
        };
      };
    })
  ];
}
