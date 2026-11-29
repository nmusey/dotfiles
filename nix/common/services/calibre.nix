{ config, lib, ... }:
let
  cfg = config.modules.services;
  library = cfg.calibre.library;
  port = 8083;
in
{
  config = lib.mkIf cfg.calibre.enable {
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
    };
    systemd.paths.calibre-web = {
      wantedBy = [ "multi-user.target" ];
      pathConfig.PathExists = "${library}/metadata.db";
    };

    modules.services.caddy.hosts.library.port = port;
  };
}
