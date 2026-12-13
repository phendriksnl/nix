# MediaMTX (stream.<domein>): kijken via HLS achter de login. Publiceren (RTSP 8554, RTMP 1935) en
# WebRTC (8889 + UDP 8189) alleen op het LAN; alles van buiten 10.0.0.0/8 en localhost wordt geweigerd.
{ config, lib, ... }:
let
  cfg = config.homelab;
  d = cfg.diensten.mediamtx;
  alles = map (action: { inherit action; }) [ "publish" "read" "playback" ];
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
          authInternalUsers = [{ user = "any"; pass = ""; ips = [ "10.0.0.0/8" "127.0.0.1/32" ]; permissions = alles; }];
          paths.all_others = { };
        };
      };
    })
  ];
}
