{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.modules.services;
  setup = import ../lib/setup.nix { inherit config lib pkgs; };
  port = 6246;
  uid = "1000";
  dataDir = "/var/lib/maintainerr";
  servarr = kind: arrPort: keyVar: ''
    id=$(json "$m/${kind}" | jq 'first(.[] | select(.serverName == "${lib.toSentenceCase kind}") | .id) // empty')
    body=$(jq -n --arg k "''$${keyVar}" '{
      serverName: "${lib.toSentenceCase kind}",
      url: "http://127.0.0.1:${toString arrPort}",
      apiKey: $k
    }')
    if [ -n "$id" ]; then
      save PUT "/${kind}/$id" "$body"
    else
      save POST /${kind} "$body"
    fi
  '';
in
{
  config = lib.mkIf cfg.maintainerr.enable (
    lib.mkMerge [
      {
        modules.services.jellyfin.enable = true;

        virtualisation.oci-containers.containers.maintainerr = {
          image = "ghcr.io/maintainerr/maintainerr:3.33.0";
          user = "${uid}:${uid}";
          networks = [ "host" ];
          volumes = [ "${dataDir}:/opt/data" ];
          environment = {
            UI_HOSTNAME = "127.0.0.1";
            UI_PORT = toString port;
          }
          // lib.optionalAttrs (config.time.timeZone != null) { TZ = config.time.timeZone; };
        };

        systemd.tmpfiles.rules = [ "d ${dataDir} 0750 ${uid} ${uid} -" ];

        systemd.services.maintainerr-setup.wants = [ "jellyfin-setup.service" ];

        modules.services.caddy.hosts.maintainerr = {
          inherit port;
          auth = true;
        };
      }
      (setup.mkSetup "maintainerr" {
        service = "podman-maintainerr";
        after = [
          "jellyfin-setup.service"
          "seerr-setup.service"
          "sonarr.service"
          "radarr.service"
        ];
        script = ''
          wait_json http://127.0.0.1:${toString port}/api/health/ready .
          m=http://127.0.0.1:${toString port}/api/settings
          save() {
            local response
            response=$(json -X "$1" "$m$2" --data "$3")
            if ! jq -e '.code == 1' <<<"$response" >/dev/null; then
              echo "maintainerr rejected $2: $(jq -r .message <<<"$response")" >&2
              return 1
            fi
          }

          wait_http http://127.0.0.1:8096/System/Info/Public
          save POST /jellyfin "$(jq -n --rawfile k ${setup.apiKeyFile "jellyfin"} \
            '{jellyfin_url: "http://127.0.0.1:8096", jellyfin_api_key: $k}')"
        ''
        + lib.optionalString cfg.sonarr.enable (servarr "sonarr" 8989 "SONARR_API_KEY")
        + lib.optionalString cfg.radarr.enable (servarr "radarr" 7878 "RADARR_API_KEY")
        + lib.optionalString cfg.seerr.enable ''
          wait_http http://127.0.0.1:${toString config.services.seerr.port}/api/v1/settings/public
          save POST /seerr "$(jq '{
            url: "http://127.0.0.1:${toString config.services.seerr.port}",
            api_key: .main.apiKey
          }' ${config.services.seerr.configDir}/settings.json)"
        '';
      })
    ]
  );
}
