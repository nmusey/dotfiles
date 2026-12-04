{
  config,
  pkgs,
  lib,
  ...
}:
let
  library = config.modules.services.calibre.library;
  setup = import ../lib/setup.nix { inherit config lib pkgs; };
  server = config.modules.services.caddy.enable;
  peers = lib.filterAttrs (name: id: id != null && name != config.networking.hostName) {
    mba = "UHNERDS-SLAXVWY-FCXJ4G3-7UO4JEK-ECWQCZ5-ZLSHXBV-OPLH3QP-3IO5YAH";
    homelab = null;
    tower = null;
  };
  calibreIgnores = pkgs.writeText "calibre-stignore" ''
    *.db-journal
    *.db-wal
    *.db-shm
    .caltrash
  '';
in
{
  config = lib.mkIf config.modules.services.sync.enable (
    lib.mkMerge [
      {
        users.groups.sync = { };
        users.users.${config.variables.global.username}.extraGroups = [ "sync" ];
        users.users.syncthing = {
          isSystemUser = true;
          extraGroups = [
            "sync"
            "srv"
          ];
          shell = "${pkgs.shadow}/bin/nologin";
        };

        services.syncthing = {
          enable = true;
          user = "syncthing";
          group = "syncthing";

          openDefaultPorts = true;

          guiAddress = "0.0.0.0:8384";
          guiPasswordFile = lib.mkIf (!server) "/etc/syncthing-gui-pwd";
          settings = {
            gui.user = lib.mkIf (!server) "nick";
            devices = lib.mapAttrs (_: id: { inherit id; }) peers;
            folders = {
              "Sync" = {
                path = "/srv/Documents/Sync";
                devices = [ "mba" ];
                ignorePerms = true;
              };
              "Calibre" = {
                path = library;
                devices = lib.attrNames peers;
                ignorePerms = true;
                versioning = {
                  type = "simple";
                  params.keep = "5";
                };
              };
            };
          };
        };

        systemd.services.syncthing.serviceConfig.UMask = "0002";
        systemd.tmpfiles.rules = [
          "d /srv/Documents      0755 ${config.variables.global.username} srv  -"
          "d /srv/Documents/Sync 2775 ${config.variables.global.username} sync -"
          "d ${library} 2775 ${config.variables.global.username} sync -"
          "L+ ${library}/.stignore - - - - ${calibreIgnores}"
        ];
      }
      (lib.mkIf server (
        setup.mkSetup "syncthing" {
          after = [ "syncthing-init.service" ];
          runtimeInputs = [ pkgs.libxml2 ];
          script = ''
            st=http://127.0.0.1:8384
            creds=$(jq -n --arg u "$ADMIN_USERNAME" --arg p "$ADMIN_PASSWORD" '{username: $u, password: $p}')
            login() {
              [ "$(curl -s -o /dev/null -w '%{http_code}' -X POST -H 'Content-Type: application/json' \
                "$st/rest/noauth/auth/password" --data "$creds")" = 204 ]
            }
            wait_http "$st/rest/noauth/health"
            if login; then
              exit 0
            fi
            key=$(xmllint --xpath 'string(configuration/gui/apikey)' ${config.services.syncthing.configDir}/config.xml)
            curl -s -o /dev/null -X PATCH -H "X-API-Key: $key" -H 'Content-Type: application/json' "$st/rest/config/gui" \
              --data "$(jq '{user: .username, password}' <<<"$creds")" || true
            sleep 5
            wait_http "$st/rest/noauth/health"
            login
          '';
        }
      ))
    ]
  );
}
