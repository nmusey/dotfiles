{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.modules.services.kosync;
  setup = import ../lib/setup.nix { inherit config lib pkgs; };
  port = 17200;
  dataDir = "/var/lib/kosync";
in
{
  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        virtualisation.oci-containers.containers.kosync = {
          image = "docker.io/koreader/kosync:v2.1.1";
          ports = [ "127.0.0.1:${toString port}:${toString port}" ];
          volumes = [ "${dataDir}:/var/lib/redis" ];
          environment.ENABLE_USER_REGISTRATION = lib.boolToString cfg.registration;
        };

        systemd.tmpfiles.rules = [ "d ${dataDir} 0750 root root -" ];

        modules.services.caddy.hosts.kosync.port = port;
      }
      (setup.mkSetup "kosync" {
        service = "podman-kosync";
        runtimeInputs = [ config.virtualisation.podman.package ];
        script = ''
          wait_http http://127.0.0.1:${toString port}/healthcheck
          until podman exec kosync redis-cli PING | grep -q PONG; do
            sleep 2
          done
          podman exec kosync redis-cli SET "user:$ADMIN_USERNAME:key" "$(cat ${setup.runDir}/admin-password-md5)" >/dev/null
        '';
      })
    ]
  );
}
