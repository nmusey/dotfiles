{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.modules.services;
  setup = import ../lib/setup.nix { inherit config lib pkgs; };
  arr = import ../lib/arr.nix { inherit config lib; };
in
{
  config = lib.mkIf cfg.sonarr.enable (
    lib.mkMerge [
      {
        services.sonarr = {
          enable = true;
          settings.auth = arr.auth;
          environmentFiles = [ "${setup.runDir}/sonarr.env" ];
        };
        users.users.sonarr.extraGroups = [ "media" ];
        modules.services.media.enable = true;
        systemd.services.sonarr.serviceConfig.UMask = lib.mkForce "0002";

        modules.services.caddy.hosts.sonarr.port = 8989;
      }
      (setup.useSecrets "sonarr")
      (setup.mkSetup "sonarr" {
        after = [ "qbittorrent.service" ];
        script = arr.setupScript {
          base = "http://127.0.0.1:8989";
          key = "$SONARR_API_KEY";
          rootFolder = "${cfg.media.dir}/tv";
          categoryField = "tvCategory";
          category = "tv";
        };
      })
    ]
  );
}
