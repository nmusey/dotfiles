{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.modules.services;
  setup = import ../lib/setup.nix { inherit config lib pkgs; };
  needsAuth = lib.any (p: p.auth) (lib.attrValues cfg.caddy.hosts);
  proxy =
    p:
    lib.optionalString p.auth ''
      basic_auth {
        "{$ADMIN_USERNAME:locked}" "{$ADMIN_PASSWORD_HASH:$2b$05$locked}"
      }
    ''
    + "reverse_proxy ${p.host}:${toString p.port}";
  acme = cfg.caddy.dnsProvider != null;
  vhost = extraConfig: { inherit extraConfig; } // lib.optionalAttrs acme { useACMEHost = cfg.caddy.domain; };
in
{
  config = lib.mkIf cfg.caddy.enable {
    modules.services.caddy.hosts.sync = lib.mkIf config.modules.services.sync.enable { port = 8384; };

    security.acme = lib.mkIf acme {
      acceptTerms = true;
      certs.${cfg.caddy.domain} = {
        extraDomainNames = [ "*.${cfg.caddy.domain}" ];
        dnsProvider = cfg.caddy.dnsProvider;
        dnsResolver = "1.1.1.1:53";
        environmentFile = config.variables.global.secretsFile;
      };
    };

    modules.services.secrets.enable = lib.mkIf needsAuth true;
    systemd.services.caddy = lib.mkIf needsAuth {
      wants = [ "app-secrets.service" ];
      after = [ "app-secrets.service" ];
      partOf = [ "app-secrets.service" ];
      serviceConfig.EnvironmentFile = [ "-${setup.runDir}/caddy.env" ];
    };

    services.caddy = {
      enable = true;
      globalConfig = lib.mkIf (!acme) "local_certs";
      virtualHosts =
        lib.mapAttrs' (
          sub: p:
          lib.nameValuePair "${sub}.${cfg.caddy.domain}" (vhost (proxy p))
        ) cfg.caddy.hosts
        // lib.optionalAttrs (cfg.caddy.landingPage != null) {
          "${cfg.caddy.domain}, www.${cfg.caddy.domain}" = vhost ''
            root * ${cfg.caddy.landingPage}
            file_server
          '';
        }
        // lib.optionalAttrs (cfg.caddy.ipHost != null) {
          "http://${cfg.caddy.address}".extraConfig = proxy cfg.caddy.hosts.${cfg.caddy.ipHost};
        };
    };

    networking.firewall = {
      allowedTCPPorts = [ 80 443 ];
      allowedUDPPorts = [ 443 ];
    };
  };
}
