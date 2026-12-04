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
  config = lib.mkIf cfg.jellyfin.enable (
    lib.mkMerge [
      {
        services.jellyfin = {
          enable = true;
          openFirewall = true;
        };
        users.users.jellyfin.extraGroups = [ "media" ];
        modules.services.media.enable = true;

        modules.services.caddy.hosts.watch.port = 8096;
      }
      (setup.mkSetup "jellyfin" {
        script = ''
          j=http://127.0.0.1:8096
          client='MediaBrowser Client="homelab-setup", Device="nixos", DeviceId="homelab-setup", Version="1.0"'
          wait_json "$j/System/Info/Public" '.Id and .Version'

          if [ "$(json "$j/System/Info/Public" | jq .StartupWizardCompleted)" != true ]; then
            json "$j/Startup/User" >/dev/null
            json -X POST "$j/Startup/Configuration" --data '{
              "ServerName": "${config.networking.hostName}",
              "UICulture": "en-US",
              "MetadataCountryCode": "CA",
              "PreferredMetadataLanguage": "en"
            }'
            json -X POST "$j/Startup/User" --data "$(jq -n --arg u "$ADMIN_USERNAME" --arg p "$ADMIN_PASSWORD" '{Name: $u, Password: $p}')"
            json -X POST "$j/Startup/Complete"
          fi

          if ! auth=$(json -X POST "$j/Users/AuthenticateByName" -H "Authorization: $client" \
            --data "$(jq -n --arg u "$ADMIN_USERNAME" --arg p "$ADMIN_PASSWORD" '{Username: $u, Pw: $p}')"); then
            echo "jellyfin rejected ADMIN_USERNAME/ADMIN_PASSWORD; its admin account was created with other credentials" >&2
            exit 1
          fi
          auth_header="Authorization: $client, Token=\"$(jq -r .AccessToken <<<"$auth")\""
          libraries=$(json -H "$auth_header" "$j/Library/VirtualFolders")
          library() {
            if ! jq -e --arg n "$1" 'any(.[]; .Name == $n)' <<<"$libraries" >/dev/null; then
              json -X POST -H "$auth_header" --data '{}' \
                "$j/Library/VirtualFolders?name=$1&collectionType=$2&paths=$(jq -rn --arg p "$3" '$p | @uri')&refreshLibrary=true"
            fi
          }
          library Movies movies ${cfg.media.dir}/movies
          library Shows tvshows ${cfg.media.dir}/tv

          api_key() {
            json -H "$auth_header" "$j/Auth/Keys" | jq -r 'first(.Items[] | select(.AppName == "homelab") | .AccessToken) // empty'
          }
          token=$(api_key)
          if [ -z "$token" ]; then
            json -X POST -H "$auth_header" "$j/Auth/Keys?app=homelab"
            token=$(api_key)
          fi
          [ -n "$token" ]
          umask 077
          printf '%s' "$token" > ${setup.apiKeyFile "jellyfin"}
        '';
      })
    ]
  );
}
