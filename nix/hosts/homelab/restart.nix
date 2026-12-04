{ lib, ... }:
let
  keepRunning = [
    "adguardhome"
    "audiobookshelf"
    "bazarr"
    "caddy"
    "cage-tty1"
    "calibre-web"
    "forgejo"
    "home-assistant"
    "immich-server"
    "jellyfin"
    "lidarr"
    "miniflux"
    "music-assistant"
    "navidrome"
    "paperless-consumer"
    "paperless-scheduler"
    "paperless-task-queue"
    "paperless-web"
    "podman-autopulse"
    "podman-kosync"
    "podman-maintainerr"
    "postgresql"
    "prowlarr"
    "qbittorrent"
    "radarr"
    "readeck"
    "redis-shared"
    "searx"
    "seerr"
    "sonarr"
    "syncthing"
    "tailscaled"
  ];
  restart = policy: {
    unitConfig.StartLimitIntervalSec = lib.mkForce 0;
    serviceConfig = {
      Restart = lib.mkForce policy;
      RestartSec = lib.mkForce "10s";
    };
  };
in
{
  systemd.services = lib.mkMerge [
    (lib.genAttrs keepRunning (_: restart "always"))
    {
      proton = restart "on-failure";
      qbittorrent.wantedBy = [ "proton.service" ];
      syncthing-init.wantedBy = [ "srv.mount" ];
    }
  ];

  systemd.paths.calibre-web.wantedBy = [ "srv.mount" ];

  services.udev.extraRules = ''
    ACTION!="remove", SUBSYSTEM=="block", ENV{ID_FS_LABEL}=="hot", TAG+="systemd", ENV{SYSTEMD_WANTS}+="srv.mount"
    ACTION!="remove", SUBSYSTEM=="block", ENV{ID_FS_LABEL}=="vault", TAG+="systemd", ENV{SYSTEMD_WANTS}+="mnt-vault.mount srv-Photos.mount"
  '';
}
