{ config, lib, ... }:
let
  cfg = config.modules.services;
  port = 3011;
  uid = "1000";
  dataDir = "/var/lib/aurral";
in
{
  config = lib.mkIf cfg.aurral.enable {
    modules.services.media.enable = true;

    virtualisation.oci-containers.containers.aurral = {
      image = "ghcr.io/lklynet/aurral:3.2.0";
      networks = [ "host" ];
      volumes = [
        "${dataDir}:/config"
        "${cfg.media.dir}:/data"
      ];
      environment = {
        PUID = uid;
        PGID = "100";
        PORT = toString port;
        LIBRARY_FOLDER = "/data/music";
        AURRAL_PUBLIC_URL = "https://aurral.${cfg.caddy.domain}";
      }
      // lib.optionalAttrs (config.time.timeZone != null) { TZ = config.time.timeZone; };
    };

    systemd.tmpfiles.rules = [ "d ${dataDir} 0750 ${uid} 100 -" ];

    modules.services.caddy.hosts.aurral.port = port;
  };
}
