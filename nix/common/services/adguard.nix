{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.modules.services;
  setup = import ../lib/setup.nix { inherit config lib pkgs; };
  port = 3002;
  setUsers = pkgs.writeShellScript "adguardhome-set-users" ''
    hash=${setup.runDir}/admin-password-bcrypt
    conf=$STATE_DIRECTORY/AdGuardHome.yaml
    [ -s "$hash" ] || exit 0
    name=$(cat ${setup.runDir}/admin-username) password=$(cat "$hash") \
      ${lib.getExe pkgs.yq-go} '.users = [{"name": strenv(name), "password": strenv(password)}]' "$conf" > "$conf.users"
    cat "$conf.users" > "$conf"
    rm "$conf.users"
  '';
in
{
  config = lib.mkIf cfg.adguard.enable {
    modules.services.secrets.enable = true;
    systemd.services.adguardhome = {
      wants = [ "app-secrets.service" ];
      after = [ "app-secrets.service" ];
      serviceConfig.ExecStartPre = lib.mkAfter [ "+${setUsers}" ];
    };

    services.adguardhome = {
      enable = true;
      settings = {
        http.address = "127.0.0.1:${toString port}";
        dns = {
          bind_hosts = [ "0.0.0.0" ];
          port = 53;
          ratelimit = 0;
          upstream_dns = [
            "https://dns.quad9.net/dns-query"
            "https://dns.adguard-dns.com/dns-query"
          ];
          bootstrap_dns = [
            "9.9.9.9"
            "94.140.14.140"
          ];
        };
        filtering = {
          protection_enabled = true;
          filtering_enabled = true;
          rewrites =
            map
              (domain: {
                inherit domain;
                answer = cfg.caddy.address;
                enabled = true;
              })
              [
                cfg.caddy.domain
                "*.${cfg.caddy.domain}"
              ];
        };
        filters = [
          {
            enabled = true;
            id = 1;
            name = "AdGuard DNS filter";
            url = "https://adguardteam.github.io/HostlistsRegistry/assets/filter_1.txt";
          }
        ];
      };
    };

    networking.firewall = {
      allowedTCPPorts = [ 53 ];
      allowedUDPPorts = [ 53 ];
    };

    modules.services.caddy.hosts.adguard.port = port;
  };
}
