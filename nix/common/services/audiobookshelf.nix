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
  config = lib.mkIf cfg.audiobookshelf.enable (
    lib.mkMerge [
      {
        services.audiobookshelf = {
          enable = true;
          port = 13378;
        };
        users.users.audiobookshelf.extraGroups = [ "media" ];
        modules.services.media.enable = true;

        modules.services.caddy.hosts.books.port = config.services.audiobookshelf.port;
      }
      (setup.mkSetup "audiobookshelf" {
        script = ''
          a=http://127.0.0.1:${toString config.services.audiobookshelf.port}
          wait_http "$a/status"
          if [ "$(json "$a/status" | jq .isInit)" != true ]; then
            json -X POST "$a/init" -o /dev/null \
              --data "$(jq -n --arg u "$ADMIN_USERNAME" --arg p "$ADMIN_PASSWORD" '{newRoot: {username: $u, password: $p}}')"
          fi
        '';
      })
    ]
  );
}
