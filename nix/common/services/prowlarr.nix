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
  base = "http://127.0.0.1:9696";
  application = name: port: keyVar: ''
    arr_upsert "$base" "$key" /api/v1/applications ${name} ${name} "$(jq -n --arg k "''$${keyVar}" '{
      prowlarrUrl: "${base}",
      baseUrl: "http://127.0.0.1:${toString port}",
      apiKey: $k
    }')" '.syncLevel = "fullSync"'
  '';
in
{
  config = lib.mkIf cfg.prowlarr.enable (
    lib.mkMerge [
      {
        services.prowlarr = {
          enable = true;
          settings.auth = arr.auth;
          environmentFiles = [ "${setup.runDir}/prowlarr.env" ];
        };
        services.flaresolverr.enable = true;

        modules.services.caddy.hosts.prowlarr.port = 9696;
      }
      (setup.useSecrets "prowlarr")
      (setup.mkSetup "prowlarr" {
        after = [
          "sonarr.service"
          "radarr.service"
          "lidarr.service"
          "flaresolverr.service"
        ];
        script = ''
          base=${base}
          key="$PROWLARR_API_KEY"
          wait_http "$base/ping"
          arr_auth "$base" "$key" v1
        ''
        + lib.optionalString cfg.sonarr.enable ''
          wait_http http://127.0.0.1:8989/ping
          ${application "Sonarr" 8989 "SONARR_API_KEY"}
        ''
        + lib.optionalString cfg.radarr.enable ''
          wait_http http://127.0.0.1:7878/ping
          ${application "Radarr" 7878 "RADARR_API_KEY"}
        ''
        + lib.optionalString cfg.lidarr.enable ''
          wait_http http://127.0.0.1:8686/ping
          ${application "Lidarr" 8686 "LIDARR_API_KEY"}
        ''
        + ''
          tag=$(arr "$base" "$key" GET /api/v1/tag | jq 'first(.[] | select(.label == "flaresolverr") | .id) // empty')
          if [ -z "$tag" ]; then
            tag=$(arr "$base" "$key" POST /api/v1/tag --data '{"label":"flaresolverr"}' | jq .id)
          fi
          flaresolverr=http://127.0.0.1:${toString config.services.flaresolverr.port}/
          if wait_http "$flaresolverr" && arr_upsert "$base" "$key" /api/v1/indexerproxy FlareSolverr FlareSolverr \
            "$(jq -n --arg h "$flaresolverr" '{host: $h}')" ".tags = [$tag]"; then
            :
          else
            echo "warning: could not add the FlareSolverr proxy to prowlarr" >&2
          fi
        '';
      })
    ]
  );
}
