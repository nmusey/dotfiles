{
  config,
  lib,
  pkgs,
  ...
}:
let
  hass = config.services.home-assistant;
  setup = import ../lib/setup.nix { inherit config lib pkgs; };
  proxy = {
    use_x_forwarded_for = true;
    trusted_proxies = [ "127.0.0.1/32" ];
  };
  defaultHttpStore = {
    version = 2;
    minor_version = 2;
    key = "http";
    data = {
      stable = {
        server_port = 8123;
        cors_allowed_origins = [ "https://cast.home-assistant.io" ];
        login_attempts_threshold = -1;
        ip_ban_enabled = true;
        ssl_profile = "modern";
        use_x_frame_options = true;
        error = null;
        error_message = null;
      };
      pending = null;
      yaml_migration_done = true;
    };
  };
in
{
  config = lib.mkIf config.modules.services.homeassistant.enable (
    lib.mkMerge [
      {
        services.home-assistant = {
          enable = true;
          extraComponents = [
            "default_config"
            "esphome"
            "homekit"
            "homekit_controller"
            "isal"
            "met"
            "music_assistant"
            "radio_browser"
          ];
          config = {
            default_config = { };
            homeassistant = {
              name = "Home";
              unit_system = "metric";
              time_zone = config.time.timeZone;
            };
            homekit = { };
            "automation ui" = "!include automations.yaml";
            "scene ui" = "!include scenes.yaml";
            "script ui" = "!include scripts.yaml";
          };
        };

        systemd.services.home-assistant.preStart = lib.mkAfter ''
          store=${hass.configDir}/.storage/http
          mkdir -p "$(dirname "$store")"
          [ -f "$store" ] || echo '${builtins.toJSON defaultHttpStore}' > "$store"
          ${lib.getExe pkgs.jq} --argjson proxy '${builtins.toJSON proxy}' '
            .data.stable += $proxy + {created_at: (.data.stable.created_at // (now | todate))}
            | if .data.pending then .data.pending += $proxy else . end
          ' "$store" > "$store.tmp"
          chmod 600 "$store.tmp"
          mv "$store.tmp" "$store"

          entries=${hass.configDir}/.storage/core.config_entries
          if [ -f "$entries" ]; then
            ${lib.getExe pkgs.jq} '
              .data.entries |= map(if .domain == "bluetooth" then .disabled_by = "user" else . end)
            ' "$entries" > "$entries.tmp"
            chmod 600 "$entries.tmp"
            mv "$entries.tmp" "$entries"
          fi
        '';

        systemd.tmpfiles.rules = map (f: "f ${hass.configDir}/${f} 0644 hass hass -") [
          "automations.yaml"
          "scenes.yaml"
          "scripts.yaml"
        ];

        networking.firewall = {
          allowedTCPPorts = [ 8123 ];
          allowedTCPPortRanges = [
            {
              from = 21063;
              to = 21070;
            }
          ];
          allowedUDPPorts = [ 5353 ];
        };

        modules.services.caddy.hosts.ha.port = 8123;
      }
      (setup.mkSetup "home-assistant" {
        script = ''
          h=http://127.0.0.1:8123
          client=$h/
          wait_http "$h/api/onboarding"
          if [ "$(curl -s -o /dev/null -w '%{http_code}' "$h/api/onboarding")" = 404 ] \
            || json "$h/api/onboarding" | jq -e 'any(.[]; .step == "user" and .done)' >/dev/null; then
            exit 0
          fi

          code=$(json -X POST "$h/api/onboarding/users" --data "$(jq -n \
            --arg n "$ADMIN_USERNAME" --arg p "$ADMIN_PASSWORD" --arg c "$client" \
            '{name: $n, username: ($n | ascii_downcase), password: $p, client_id: $c, language: "en"}')" | jq -r .auth_code)
          token=$(curl -fsS -X POST "$h/auth/token" -d grant_type=authorization_code -d "code=$code" -d "client_id=$client" | jq -r .access_token)
          bearer="Authorization: Bearer $token"
          json -X POST -H "$bearer" "$h/api/onboarding/core_config" -o /dev/null
          json -X POST -H "$bearer" "$h/api/onboarding/analytics" -o /dev/null
          json -X POST -H "$bearer" "$h/api/onboarding/integration" -o /dev/null \
            --data "$(jq -n --arg c "$client" '{client_id: $c, redirect_uri: ($c + "?auth_callback=1")}')"
        '';
      })
    ]
  );
}
