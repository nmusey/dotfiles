{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.modules.services;
  setup = import ../lib/setup.nix { inherit config lib pkgs; };
  redis = config.services.redis.servers.shared;
in
{
  config = lib.mkIf cfg.paperless.enable (
    lib.mkMerge (
      [
        {
          services.paperless = {
            enable = true;
            address = "127.0.0.1";
            port = 28981;
            database.createLocally = true;
            environmentFile = "${setup.runDir}/paperless.env";
            settings = {
              PAPERLESS_URL = "https://docs.${cfg.caddy.domain}";
              PAPERLESS_OCR_LANGUAGE = "eng";
              PAPERLESS_REDIS = lib.mkIf cfg.valkey.enable "unix://${redis.unixSocket}?db=1";
            };
          };
          systemd.services.paperless-scheduler.serviceConfig.TimeoutStartSec = "15min";
          users.users.paperless.extraGroups = lib.mkIf cfg.valkey.enable [ redis.group ];

          modules.services.caddy.hosts.docs.port = config.services.paperless.port;
        }
      ]
      ++ map setup.useSecrets [
        "paperless-secret-key"
        "paperless-scheduler"
        "paperless-task-queue"
        "paperless-consumer"
        "paperless-web"
      ]
    )
  );
}
