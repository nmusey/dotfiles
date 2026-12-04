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
  config = lib.mkIf cfg.radarr.enable (
    lib.mkMerge [
      {
        services.radarr = {
          enable = true;
          settings.auth = arr.auth;
          environmentFiles = [ "${setup.runDir}/radarr.env" ];
        };
        users.users.radarr.extraGroups = [ "media" ];
        modules.services.media.enable = true;
        systemd.services.radarr.serviceConfig.UMask = lib.mkForce "0002";

        modules.services.caddy.hosts.radarr.port = 7878;
      }
      (setup.useSecrets "radarr")
      (setup.mkSetup "radarr" {
        after = [ "qbittorrent.service" ];
        script = arr.setupScript {
          base = "http://127.0.0.1:7878";
          key = "$RADARR_API_KEY";
          rootFolder = "${cfg.media.dir}/movies";
          categoryField = "movieCategory";
          category = "movies";
        };
      })
    ]
  );
}
