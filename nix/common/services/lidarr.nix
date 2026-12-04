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
  config = lib.mkIf cfg.lidarr.enable (
    lib.mkMerge [
      {
        services.lidarr = {
          enable = true;
          settings.auth = arr.auth;
          environmentFiles = [ "${setup.runDir}/lidarr.env" ];
        };
        users.users.lidarr.extraGroups = [ "media" ];
        modules.services.media.enable = true;
        systemd.services.lidarr.serviceConfig.UMask = lib.mkForce "0002";

        modules.services.caddy.hosts.lidarr.port = 8686;
      }
      (setup.useSecrets "lidarr")
      (setup.mkSetup "lidarr" {
        after = [ "qbittorrent.service" ];
        script = arr.setupScript {
          base = "http://127.0.0.1:8686";
          key = "$LIDARR_API_KEY";
          apiVersion = "v1";
          rootFolder = "${cfg.media.dir}/music";
          categoryField = "musicCategory";
          category = "music";
          prepare = ''
            quality=$(arr "$base" "$key" GET /api/v1/qualityprofile | jq '.[0].id')
            metadata=$(arr "$base" "$key" GET /api/v1/metadataprofile | jq 'first(.[] | select(.name != "None") | .id)')
            fields=$(jq -n --argjson q "$quality" --argjson m "$metadata" '{
              name: "Music",
              defaultQualityProfileId: $q,
              defaultMetadataProfileId: $m,
              defaultMonitorOption: "none",
              defaultNewItemMonitorOption: "none",
              defaultTags: []
            }')
          '';
          rootFolderFields = "$fields";
        };
      })
    ]
  );
}
