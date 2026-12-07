{ config, lib, ... }:
let
  cfg = config.modules.services;
  port = 8688;
  uid = "1000";
  dataDir = "/var/lib/droppedneedle";
  dirs = [
    "config"
    "data"
    "plugins"
    "imports"
  ];
in
{
  config = lib.mkIf cfg.droppedneedle.enable {
    modules.services.media.enable = true;

    virtualisation.oci-containers.containers.droppedneedle = {
      image = "docker.io/droppedneedle/droppedneedle:v3.3.0";
      networks = [ "host" ];
      volumes = [
        "${dataDir}/config:/app/config"
        "${dataDir}/data:/app/cache"
        "${dataDir}/plugins:/app/plugins"
        "${dataDir}/imports:/app/imports"
        "${cfg.media.dir}:/data"
      ];
      environment = {
        PUID = uid;
        PGID = "100";
        UMASK = "002";
        PORT = toString port;
        BIND_HOST = "127.0.0.1";
      }
      // lib.optionalAttrs (config.time.timeZone != null) { TZ = config.time.timeZone; };
    };

    systemd.tmpfiles.rules = map (dir: "d ${dataDir}/${dir} 0750 ${uid} 100 -") ([ "" ] ++ dirs);

    modules.services.caddy.hosts.droppedneedle.port = port;
  };
}
