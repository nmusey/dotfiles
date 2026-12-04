{
  config,
  lib,
  pkgs,
  ...
}:
let
  setup = import ../lib/setup.nix { inherit config lib pkgs; };
in
{
  config = lib.mkIf config.modules.services.musicassistant.enable (
    lib.mkMerge [
      {
        services.music-assistant = {
          enable = true;
          openFirewall = true;
          providers = [
            "airplay"
            "chromecast"
            "dlna"
            "filesystem_local"
            "hass"
            "hass_players"
            "jellyfin"
            "opensubsonic"
            "radiobrowser"
            "snapcast"
            "sonos"
            "spotify"
            "tidal"
            "ytmusic"
          ];
        };
        networking.firewall.allowedTCPPorts = [
          8095
          8097
        ];

        modules.services.caddy.hosts.speakers.port = 8095;
      }
      (setup.mkSetup "music-assistant" {
        script = ''
          m=http://127.0.0.1:8095
          wait_http "$m/setup"
          response=$(curl -s -X POST -H 'Content-Type: application/json' "$m/setup" \
            --data "$(jq -n --arg u "$ADMIN_USERNAME" --arg p "$ADMIN_PASSWORD" '{username: $u, password: $p, device_name: "homelab-setup"}')")
          if token=$(jq -er '.token' <<<"$response"); then
            json -X POST "$m/api" -H "Authorization: Bearer $token" -o /dev/null \
              --data '{"command": "config/onboard_complete", "message_id": "setup"}'
          elif ! jq -e '.error == "Setup already completed"' <<<"$response" >/dev/null; then
            echo "music assistant setup failed: $response" >&2
            exit 1
          fi
        '';
      })
    ]
  );
}
