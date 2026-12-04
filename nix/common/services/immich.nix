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
  config = lib.mkIf cfg.immich.enable (
    lib.mkMerge [
      {
        services.immich = {
          enable = true;
          host = "127.0.0.1";
          port = 2283;
          machine-learning.enable = cfg.immich.machineLearning;
          settings.server.externalDomain = "https://photos.${cfg.caddy.domain}";
          redis = lib.mkIf cfg.valkey.enable {
            enable = false;
            host = redis.unixSocket;
          };
        };
        users.users.immich.extraGroups = lib.mkIf cfg.valkey.enable [ redis.group ];

        modules.services.caddy.hosts.photos.port = config.services.immich.port;
      }
      (setup.mkSetup "immich" {
        service = "immich-server";
        script = ''
          i=http://127.0.0.1:${toString config.services.immich.port}/api
          wait_http "$i/server/config"
          if [ "$(json "$i/server/config" | jq .isInitialized)" != true ]; then
            json -X POST "$i/auth/admin-sign-up" -o /dev/null --data "$(jq -n \
              --arg u "$ADMIN_USERNAME" --arg p "$ADMIN_PASSWORD" --arg e "$ADMIN_EMAIL" \
              '{name: $u, email: $e, password: $p}')"
          fi
        '';
      })
    ]
  );
}
