{
  config,
  lib,
  pkgs,
  ...
}:
let
  external = [
    "noatime"
    "nofail"
    "x-systemd.device-timeout=30s"
  ];
  vault = subvol: {
    device = "/dev/disk/by-label/vault";
    fsType = "btrfs";
    options = [
      "subvol=${subvol}"
      "compress=zstd"
    ]
    ++ external;
  };
  mirrors = {
    documents = "/srv/Documents";
    music = "${config.modules.services.media.dir}/music";
  };
  needs =
    mount: paths: units:
    lib.genAttrs units (_: {
      unitConfig.RequiresMountsFor = paths;
      wantedBy = [ mount ];
    });
in
{
  fileSystems = {
    "/srv" = {
      device = "/dev/disk/by-label/hot";
      fsType = "ext4";
      options = external;
    };
    "/mnt/vault" = vault "/";
    "/srv/Photos" = vault "photos";
  };

  services.btrfs.autoScrub = {
    enable = true;
    fileSystems = [ "/mnt/vault" ];
    interval = "monthly";
  };

  services.immich.mediaLocation = "/srv/Photos";
  services.paperless.mediaDir = "/srv/Documents/Paperless";

  systemd.services = lib.mkMerge [
    (needs "srv.mount" [ "/srv/media" ] [
      "jellyfin"
      "radarr"
      "sonarr"
      "lidarr"
      "bazarr"
      "qbittorrent"
      "audiobookshelf"
      "navidrome"
      "podman-aurral"
      "podman-droppedneedle"
    ])
    (needs "srv-Photos.mount" [ "/srv/Photos" ] [ "immich-server" ])
    (needs "srv.mount" [ "/srv/Documents" ] [
      "syncthing"
      "calibre-web"
      "paperless-web"
      "paperless-consumer"
      "paperless-task-queue"
      "paperless-scheduler"
    ])
    {
      vault-mirror = {
        description = "Mirror SSD documents and music to the RAID and snapshot them";
        unitConfig.RequiresMountsFor = [
          "/srv"
          "/mnt/vault"
        ];
        path = [
          pkgs.rsync
          pkgs.btrfs-progs
          pkgs.coreutils
        ];
        serviceConfig = {
          Type = "oneshot";
          Nice = 19;
          IOSchedulingClass = "idle";
        };
        script = ''
          set -euo pipefail
          stamp=$(date +%Y-%m-%d_%H%M)
          cutoff=$(date -d '-30 days' +%Y-%m-%d_%H%M)
        ''
        + lib.concatStrings (
          lib.mapAttrsToList (name: src: ''
            [ -d /mnt/vault/${name} ] || btrfs subvolume create /mnt/vault/${name}
            rsync -aHAX --delete ${src}/ /mnt/vault/${name}/
            mkdir -p /mnt/vault/.snapshots/${name}
            btrfs subvolume snapshot -r /mnt/vault/${name} /mnt/vault/.snapshots/${name}/$stamp
            for snap in /mnt/vault/.snapshots/${name}/*; do
              if [[ $(basename "$snap") < $cutoff ]]; then
                btrfs subvolume delete "$snap"
              fi
            done
          '') mirrors
        );
      };
    }
  ];

  systemd.timers.vault-mirror = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "00/4:00";
      Persistent = true;
    };
  };
}
