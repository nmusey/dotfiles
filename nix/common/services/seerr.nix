{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.modules.services;
  setup = import ../lib/setup.nix { inherit config lib pkgs; };
  dvr =
    {
      kind,
      port,
      keyVar,
      dir,
      extra,
    }:
    ''
      if [ "$(seerr GET /settings/${kind} | jq length)" = 0 ]; then
        base=http://127.0.0.1:${toString port}
        wait_http "$base/ping"
        profile=$(arr "$base" "''$${keyVar}" GET /api/v3/qualityprofile | jq 'first(.[])')
        seerr POST /settings/${kind} --data "$(jq -n --arg k "''$${keyVar}" --argjson profile "$profile" '{
          name: "${lib.toSentenceCase kind}",
          hostname: "127.0.0.1",
          port: ${toString port},
          apiKey: $k,
          useSsl: false,
          baseUrl: "",
          activeProfileId: $profile.id,
          activeProfileName: $profile.name,
          activeDirectory: "${dir}",
          tags: [],
          is4k: false,
          isDefault: true,
          externalUrl: "https://${kind}.${cfg.caddy.domain}",
          syncEnabled: true,
          preventSearch: false,
          tagRequests: false,
          overrideRule: []
        } + ${extra}')" >/dev/null
      fi
    '';
in
{
  config = lib.mkIf cfg.seerr.enable (
    lib.mkMerge [
      {
        services.seerr = {
          enable = true;
          stateRevision = 1;
        };

        modules.services.caddy.hosts.media.port = config.services.seerr.port;
      }
      (setup.mkSetup "seerr" {
        after = [
          "jellyfin-setup.service"
          "sonarr.service"
          "radarr.service"
        ];
        script = ''
          s=http://127.0.0.1:${toString config.services.seerr.port}/api/v1
          wait_http "$s/settings/public"
          if [ "$(json "$s/settings/public" | jq .initialized)" = true ]; then
            exit 0
          fi

          wait_http http://127.0.0.1:8096/System/Info/Public
          for attempt in $(seq 1 30); do
            if json -X POST "$s/auth/jellyfin" -o /dev/null --data "$(jq -n \
              --arg u "$ADMIN_USERNAME" --arg p "$ADMIN_PASSWORD" --arg e "$ADMIN_EMAIL" '{
                username: $u,
                password: $p,
                email: $e,
                hostname: "127.0.0.1",
                port: 8096,
                useSsl: false,
                urlBase: "",
                serverType: 2
              }')"; then
              break
            fi
            [ "$attempt" -lt 30 ] || exit 1
            sleep 10
          done

          apikey=$(jq -r .main.apiKey ${config.services.seerr.configDir}/settings.json)
          seerr() {
            local method=$1 path=$2
            shift 2
            json -X "$method" -H "X-Api-Key: $apikey" "$s$path" "$@"
          }

          if libraries=$(seerr POST /settings/jellyfin/library/sync); then
            for id in $(jq -r '.[].id' <<<"$libraries"); do
              seerr PUT "/settings/jellyfin/library/$id" --data '{"enabled":true}' >/dev/null
            done
          fi
        ''
        + lib.optionalString cfg.sonarr.enable (dvr {
          kind = "sonarr";
          port = 8989;
          keyVar = "SONARR_API_KEY";
          dir = "${cfg.media.dir}/tv";
          extra = ''{seriesType: "standard", animeSeriesType: "anime", enableSeasonFolders: true, monitorNewItems: "all"}'';
        })
        + lib.optionalString cfg.radarr.enable (dvr {
          kind = "radarr";
          port = 7878;
          keyVar = "RADARR_API_KEY";
          dir = "${cfg.media.dir}/movies";
          extra = ''{minimumAvailability: "released"}'';
        })
        + ''
          seerr POST /settings/initialize >/dev/null
        '';
      })
    ]
  );
}
