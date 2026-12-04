{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.modules.services;
  setup = import ../lib/setup.nix { inherit config lib pkgs; };
  inherit (setup) runDir stateDir;
  hashPbkdf2 = pkgs.writers.writePython3 "pbkdf2-qbittorrent" { } ''
    import base64
    import hashlib
    import os

    salt = os.urandom(16)
    key = hashlib.pbkdf2_hmac(
        "sha512", os.environ["ADMIN_PASSWORD"].encode(), salt, 100000
    )
    salt64 = base64.b64encode(salt).decode()
    key64 = base64.b64encode(key).decode()
    print(f"@ByteArray({salt64}:{key64})", end="")
  '';
in
{
  config = lib.mkIf cfg.secrets.enable {
    systemd.services.app-secrets = {
      description = "Derive service credentials and API keys from ${config.variables.global.secretsFile}";
      wantedBy = [ "multi-user.target" ];
      unitConfig.ConditionPathExists = config.variables.global.secretsFile;
      path = [
        pkgs.coreutils
        pkgs.openssl
        pkgs.mkpasswd
        pkgs.getent
      ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        EnvironmentFile = config.variables.global.secretsFile;
        UMask = "0077";
      };
      script = ''
        : "''${ADMIN_USERNAME:?ADMIN_USERNAME is missing from ${config.variables.global.secretsFile}}"
        : "''${ADMIN_PASSWORD:?ADMIN_PASSWORD is missing from ${config.variables.global.secretsFile}}"
        email=''${ADMIN_EMAIL:-$ADMIN_USERNAME@${cfg.caddy.domain}}

        install -d -m 0700 ${stateDir}
        install -d -m 0711 ${runDir}
        cd ${runDir}

        for app in ${lib.concatStringsSep " " setup.apiKeyApps}; do
          [ -s "${stateDir}/$app-api-key" ] || openssl rand -hex 16 > "${stateDir}/$app-api-key"
        done
        key() { cat "${stateDir}/$1-api-key"; }

        printf '%s' "$ADMIN_USERNAME" > admin-username
        printf '%s' "$ADMIN_PASSWORD" > admin-password
        printf '%s' "$email" > admin-email
        printf '%s' "$ADMIN_PASSWORD" | md5sum | cut -d' ' -f1 | tr -d '\n' > admin-password-md5
        printf '%s\n' "$ADMIN_PASSWORD" | mkpasswd -m bcrypt -s | tr -d '\n' > admin-password-bcrypt
        ${hashPbkdf2} > admin-password-pbkdf2

        {
          echo "ADMIN_EMAIL=$email"
          ${lib.concatMapStrings (app: ''
            echo "${lib.toUpper app}_API_KEY=$(key ${app})"
          '') setup.apiKeyApps}
        } > setup.env

        for app in sonarr radarr lidarr prowlarr; do
          echo "''${app^^}__AUTH__APIKEY=$(key "$app")" > "$app.env"
        done

        {
          echo "ADMIN_USERNAME=$ADMIN_USERNAME"
          echo "ADMIN_PASSWORD_HASH=$(cat admin-password-bcrypt)"
        } > caddy.env

        {
          echo "PAPERLESS_ADMIN_USER=$ADMIN_USERNAME"
          echo "PAPERLESS_ADMIN_PASSWORD=$ADMIN_PASSWORD"
          echo "PAPERLESS_ADMIN_MAIL=$email"
        } > paperless.env
        if getent group paperless >/dev/null; then
          chgrp paperless paperless.env
          chmod 0640 paperless.env
        fi
      '';
    };
  };
}
