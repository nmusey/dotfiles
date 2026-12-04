{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.modules.services;
  setup = import ../lib/setup.nix { inherit config lib pkgs; };
  port = 2875;
  uid = "1000";
  dataDir = "/var/lib/autopulse";
  configFile = "${setup.runDir}/autopulse.json";
  settings = {
    app = {
      hostname = "127.0.0.1";
      inherit port;
      database_url = "sqlite://data/autopulse.db";
      secure_cookies = true;
      trusted_proxies = [ "127.0.0.1" ];
    };
    triggers = {
      manual.type = "manual";
    }
    // lib.optionalAttrs cfg.sonarr.enable { sonarr.type = "sonarr"; }
    // lib.optionalAttrs cfg.radarr.enable { radarr.type = "radarr"; };
    targets.jellyfin = {
      type = "jellyfin";
      url = "http://127.0.0.1:8096";
    };
  };
  webhook = name: arrPort: keyVar: events: ''
    base=http://127.0.0.1:${toString arrPort}
    wait_http "$base/ping"
    arr_upsert "$base" "''$${keyVar}" /api/v3/notification Webhook Autopulse "$(jq -n \
      --arg u "$ADMIN_USERNAME" --arg p "$ADMIN_PASSWORD" '{
        url: "http://127.0.0.1:${toString port}/triggers/${name}",
        method: 1,
        username: $u,
        password: $p
      }')" '${lib.concatMapStringsSep " | " (event: ".${event} = true") events}'
  '';
in
{
  config = lib.mkIf cfg.autopulse.enable (
    lib.mkMerge [
      {
        modules.services.jellyfin.enable = true;

        virtualisation.oci-containers.containers.autopulse = {
          image = "ghcr.io/dan-online/autopulse:v2.1.0-sqlite";
          user = "${uid}:${uid}";
          networks = [ "host" ];
          volumes = [
            "${dataDir}:/app/data"
            "${configFile}:/app/config.json:ro"
          ];
        };

        systemd.tmpfiles.rules = [ "d ${dataDir} 0750 ${uid} ${uid} -" ];

        systemd.services.podman-autopulse = {
          wants = [ "jellyfin-setup.service" ];
          after = [ "jellyfin-setup.service" ];
          preStart = ''
            umask 077
            ${lib.getExe pkgs.jq} \
              --rawfile username ${setup.runDir}/admin-username \
              --rawfile password ${setup.runDir}/admin-password \
              --rawfile token ${setup.apiKeyFile "jellyfin"} \
              '.auth = {username: $username, password: $password} | .targets.jellyfin.token = $token' \
              ${pkgs.writeText "autopulse.json" (builtins.toJSON settings)} > ${configFile}
            chown ${uid}:${uid} ${configFile}
          '';
        };

        modules.services.caddy.hosts.autopulse.port = port;
      }
      (setup.useSecrets "podman-autopulse")
      (setup.mkSetup "autopulse" {
        service = "podman-autopulse";
        after = [
          "sonarr.service"
          "radarr.service"
        ];
        script = ''
          wait_http http://127.0.0.1:${toString port}/stats
        ''
        + lib.optionalString cfg.sonarr.enable (
          webhook "sonarr" 8989 "SONARR_API_KEY" [
            "onDownload"
            "onUpgrade"
            "onRename"
            "onSeriesDelete"
            "onEpisodeFileDelete"
          ]
        )
        + lib.optionalString cfg.radarr.enable (
          webhook "radarr" 7878 "RADARR_API_KEY" [
            "onDownload"
            "onUpgrade"
            "onRename"
            "onMovieDelete"
            "onMovieFileDelete"
          ]
        );
      })
    ]
  );
}
