{
  config,
  lib,
  pkgs,
}:
rec {
  runDir = "/run/app-secrets";
  stateDir = "/var/lib/app-secrets";
  setupEnv = "${runDir}/setup.env";
  apiKeyApps = [
    "sonarr"
    "radarr"
    "lidarr"
    "prowlarr"
    "bazarr"
  ];
  apiKeyFile = app: "${stateDir}/${app}-api-key";

  useSecrets = unit: {
    modules.services.secrets.enable = true;
    systemd.services.${unit} = {
      after = [ "app-secrets.service" ];
      requires = [ "app-secrets.service" ];
      partOf = [ "app-secrets.service" ];
    };
  };

  helpers = ''
    wait_http() {
      local code
      for _ in $(seq 1 150); do
        code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "$1" || true)
        if [ "$code" != 000 ] && [ "$code" -lt 500 ]; then
          return 0
        fi
        sleep 2
      done
      echo "timed out waiting for $1" >&2
      return 1
    }

    wait_json() {
      for _ in $(seq 1 180); do
        if curl -fsS --max-time 10 "$1" 2>/dev/null | jq -e "$2" >/dev/null 2>&1; then
          return 0
        fi
        sleep 10
      done
      echo "timed out waiting for $1 to match $2" >&2
      return 1
    }

    json() {
      curl -fsS --retry 5 --retry-all-errors --retry-delay 3 -H 'Content-Type: application/json' "$@"
    }

    arr() {
      local base=$1 key=$2 method=$3 path=$4
      shift 4
      json -X "$method" -H "X-Api-Key: $key" "$base$path" "$@"
    }

    arr_auth() {
      local base=$1 key=$2 version=$3 host
      host=$(arr "$base" "$key" GET "/api/$version/config/host")
      jq --arg u "$ADMIN_USERNAME" --arg p "$ADMIN_PASSWORD" '
        .authenticationMethod = "forms"
        | .authenticationRequired = "enabled"
        | .username = $u
        | .password = $p
        | .passwordConfirmation = $p
      ' <<<"$host" | arr "$base" "$key" PUT "/api/$version/config/host/$(jq .id <<<"$host")" --data @- >/dev/null
    }

    arr_upsert() {
      local base=$1 key=$2 path=$3 impl=$4 name=$5 fields=$6 extra=''${7:-.} current body id
      current=$(arr "$base" "$key" GET "$path" | jq --arg n "$name" 'first(.[] | select(.name == $n)) // empty')
      if [ -z "$current" ]; then
        current=$(arr "$base" "$key" GET "$path/schema" | jq --arg i "$impl" 'first(.[] | select(.implementation == $i))')
      fi
      body=$(jq --arg n "$name" --argjson f "$fields" "
        .name = \$n
        | .enable = true
        | .fields |= map(.name as \$k | if \$f | has(\$k) then .value = \$f[\$k] else . end)
        | $extra
      " <<<"$current")
      id=$(jq '.id // empty' <<<"$body")
      if [ -n "$id" ]; then
        arr "$base" "$key" PUT "$path/$id?forceSave=true" --data "$body" >/dev/null
      else
        arr "$base" "$key" POST "$path?forceSave=true" --data "$body" >/dev/null
      fi
    }

    arr_root_folder() {
      local base=$1 key=$2 version=$3 dir=$4 fields=$5
      if ! arr "$base" "$key" GET "/api/$version/rootfolder" | jq -e --arg d "$dir" 'any(.[]; .path == $d or .path == ($d + "/"))' >/dev/null; then
        arr "$base" "$key" POST "/api/$version/rootfolder" --data "$(jq -n --arg d "$dir" --argjson f "$fields" '$f + {path: $d}')" >/dev/null
      fi
    }
  '';

  mkSetup =
    name:
    {
      service ? name,
      after ? [ ],
      runtimeInputs ? [ ],
      script,
    }:
    lib.mkMerge [
      (useSecrets "${name}-setup")
      {
        systemd.services."${name}-setup" = {
          description = "Configure ${name} accounts and integrations";
          wantedBy = [ "${service}.service" ];
          after = [ "${service}.service" ] ++ after;
          unitConfig = {
            StartLimitIntervalSec = "2h";
            StartLimitBurst = 30;
          };
          serviceConfig = {
            Type = "oneshot";
            Restart = "on-failure";
            RestartSec = "1min";
            EnvironmentFile = [
              config.variables.global.secretsFile
              setupEnv
            ];
            ExecStart = lib.getExe (
              pkgs.writeShellApplication {
                name = "${name}-setup";
                runtimeInputs = [
                  pkgs.curl
                  pkgs.jq
                  pkgs.coreutils
                ]
                ++ runtimeInputs;
                text = helpers + script;
              }
            );
          };
        };
      }
    ];
}
