{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.modules.services;
  setup = import ../lib/setup.nix { inherit config lib pkgs; };
  port = 3001;
in
{
  config = lib.mkIf cfg.forgejo.enable (
    lib.mkMerge [
      {
        services.forgejo = {
          enable = true;
          database.type = "postgres";
          lfs.enable = true;
          settings = {
            server = {
              DOMAIN = "git.${cfg.caddy.domain}";
              ROOT_URL = "https://git.${cfg.caddy.domain}/";
              HTTP_ADDR = "127.0.0.1";
              HTTP_PORT = port;
            };
            service.DISABLE_REGISTRATION = true;
            session.COOKIE_SECURE = true;
            cache = lib.mkIf cfg.valkey.enable {
              ADAPTER = "redis";
              HOST = "network=unix,addr=${config.services.redis.servers.shared.unixSocket},db=2";
            };
          };
        };
        users.users.forgejo.extraGroups = lib.mkIf cfg.valkey.enable [
          config.services.redis.servers.shared.group
        ];

        systemd.services.forgejo = {
          serviceConfig.LoadCredential = map (f: "${f}:${setup.runDir}/${f}") [
            "admin-username"
            "admin-password"
            "admin-email"
          ];
          preStart = lib.mkAfter ''
            admin="${lib.getExe config.services.forgejo.package} admin user"
            user=$(cat "$CREDENTIALS_DIRECTORY/admin-username")
            password=$(cat "$CREDENTIALS_DIRECTORY/admin-password")
            email=$(cat "$CREDENTIALS_DIRECTORY/admin-email")
            $admin create --admin --username "$user" --password "$password" --email "$email" --must-change-password=false 2>/dev/null \
              || $admin change-password --username "$user" --password "$password" --must-change-password=false
          '';
        };

        modules.services.caddy.hosts.git.port = port;
      }
      (setup.useSecrets "forgejo")
    ]
  );
}
