{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.modules.services;
  setup = import ../lib/setup.nix { inherit config lib pkgs; };
  port = 8082;
  createAdmin = pkgs.writeShellScript "readeck-admin" ''
    exec ${lib.getExe config.services.readeck.package} user -config config.toml \
      -u "$(cat "$CREDENTIALS_DIRECTORY/admin-username")" \
      -p "$(cat "$CREDENTIALS_DIRECTORY/admin-password")" \
      -email "$(cat "$CREDENTIALS_DIRECTORY/admin-email")" \
      -group admin
  '';
in
{
  config = lib.mkIf cfg.readeck.enable (
    lib.mkMerge [
      {
        services.readeck = {
          enable = true;
          environmentFile = config.variables.global.secretsFile;
          settings.server = {
            host = "127.0.0.1";
            inherit port;
            allowed_hosts = [ "read.${cfg.caddy.domain}" ];
            trusted_proxies = [ "127.0.0.1" ];
          };
        };
        systemd.services.readeck.serviceConfig = {
          LoadCredential = map (f: "${f}:${setup.runDir}/${f}") [
            "admin-username"
            "admin-password"
            "admin-email"
          ];
          ExecStartPre = lib.mkAfter [ createAdmin ];
        };

        modules.services.caddy.hosts.read.port = port;
      }
      (setup.useSecrets "readeck")
    ]
  );
}
