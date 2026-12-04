{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.modules.services;
  setup = import ../lib/setup.nix { inherit config lib pkgs; };
in
{
  config = lib.mkIf cfg.bazarr.enable (
    lib.mkMerge [
      {
        services.bazarr = {
          enable = true;
          settings = {
            auth = {
              type = "form";
              username._secret = "${setup.runDir}/admin-username";
              password._secret = "${setup.runDir}/admin-password-md5";
              apikey._secret = setup.apiKeyFile "bazarr";
            };
            general = {
              use_sonarr = cfg.sonarr.enable;
              use_radarr = cfg.radarr.enable;
            };
            sonarr = lib.mkIf cfg.sonarr.enable {
              ip = "127.0.0.1";
              port = 8989;
              apikey._secret = setup.apiKeyFile "sonarr";
            };
            radarr = lib.mkIf cfg.radarr.enable {
              ip = "127.0.0.1";
              port = 7878;
              apikey._secret = setup.apiKeyFile "radarr";
            };
          };
        };
        users.users.bazarr.extraGroups = [ "media" ];
        modules.services.media.enable = true;
        systemd.services.bazarr.serviceConfig.UMask = lib.mkForce "0002";

        modules.services.caddy.hosts.bazarr.port = 6767;
      }
      (setup.useSecrets "bazarr")
    ]
  );
}
