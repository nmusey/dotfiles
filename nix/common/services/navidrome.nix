{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.modules.services;
  setup = import ../lib/setup.nix { inherit config lib pkgs; };
  port = 4533;
in
{
  config = lib.mkIf cfg.navidrome.enable (
    lib.mkMerge [
      {
        services.navidrome = {
          enable = true;
          settings = {
            Address = "127.0.0.1";
            Port = port;
            MusicFolder = "${cfg.media.dir}/music";
            Plugins.Enabled = false;
          };
        };
        users.users.navidrome.extraGroups = [ "media" ];
        modules.services.media.enable = true;

        modules.services.caddy.hosts.music.port = port;
      }
      (setup.mkSetup "navidrome" {
        script = ''
          n=http://127.0.0.1:${toString port}
          wait_http "$n/ping"
          code=$(curl -s -o /dev/null -w '%{http_code}' -X POST -H 'Content-Type: application/json' "$n/auth/createAdmin" \
            --data "$(jq -n --arg u "$ADMIN_USERNAME" --arg p "$ADMIN_PASSWORD" '{username: $u, password: $p}')")
          case $code in
            200 | 403) ;;
            *) echo "creating the navidrome admin failed with HTTP $code" >&2; exit 1 ;;
          esac
        '';
      })
    ]
  );
}
