{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.modules.services;
  library = cfg.calibre.library;
  port = 8084;
  setup = import ../lib/setup.nix { inherit config lib pkgs; };
  calibreWeb = config.services.calibre-web;
  dataDir =
    if lib.hasPrefix "/" calibreWeb.dataDir then
      calibreWeb.dataDir
    else
      "/var/lib/${calibreWeb.dataDir}";
  appDb = "${dataDir}/app.db";
  setAdmin = pkgs.writeShellScript "calibre-web-set-admin" ''
    set -eu
    if [ -z "''${ADMIN_USERNAME:-}" ] || [ -z "''${ADMIN_PASSWORD:-}" ]; then
      exit 0
    fi
    name=$(printf '%s' "$ADMIN_USERNAME" | sed "s/'/'''/g")
    ${pkgs.sqlite}/bin/sqlite3 ${appDb} "
      update settings set config_password_policy = 0;
      update user set name = '$name'
        where id = (select min(id) from user where role & 1)
        and not exists (select 1 from user where lower(name) = lower('$name'));
    "
    ${calibreWeb.package}/bin/calibre-web -p ${appDb} -g ${dataDir}/gdrive.db \
      -s "$ADMIN_USERNAME:$ADMIN_PASSWORD"
  '';
in
{
  config = lib.mkIf cfg.calibre.enable (
    lib.mkMerge [
      (setup.useSecrets "calibre-web")
      {
        modules.services.sync.enable = true;

        services.calibre-web = {
          enable = true;
          listen = {
            ip = "127.0.0.1";
            inherit port;
          };
          options = {
            calibreLibrary = library;
            enableKepubify = true;
          };
        };
        users.users.calibre-web.extraGroups = [ "sync" ];

        systemd.services.calibre-web = {
          wantedBy = lib.mkForce [ ];
          unitConfig.ConditionPathExists = "${library}/metadata.db";
          serviceConfig = {
            EnvironmentFile = config.variables.global.secretsFile;
            ExecStartPre = lib.mkAfter [ setAdmin ];
          };
        };
        systemd.paths.calibre-web = {
          wantedBy = [ "multi-user.target" ];
          pathConfig.PathExists = "${library}/metadata.db";
        };

        modules.services.caddy.hosts.library.port = port;
      }
    ]
  );
}
