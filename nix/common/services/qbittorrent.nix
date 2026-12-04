{
  config,
  lib,
  options,
  pkgs,
  ...
}:
let
  cfg = config.modules.services;
  setup = import ../lib/setup.nix { inherit config lib pkgs; };
  profile = config.services.qbittorrent.profileDir;
  setCredentials = pkgs.writeShellScript "qbittorrent-set-credentials" ''
    conf=${profile}/qBittorrent/config/qBittorrent.conf
    user=$(cat "$CREDENTIALS_DIRECTORY/admin-username")
    hash=$(cat "$CREDENTIALS_DIRECTORY/admin-password-pbkdf2")
    ${lib.getExe pkgs.gawk} -v u="$user" -v h="$hash" '
      /^WebUI\\(Username|Password_PBKDF2)=/ { next }
      { print }
      $0 == "[Preferences]" { print "WebUI\\Username=" u; print "WebUI\\Password_PBKDF2=\"" h "\"" }
    ' "$conf" > "$conf.tmp"
    mv "$conf.tmp" "$conf"
  '';
  waitForEndpoint = pkgs.writeShellScript "proton-wait-for-endpoint" ''
    PATH=${
      lib.makeBinPath [
        pkgs.coreutils
        pkgs.gnused
        pkgs.iputils
      ]
    }
    endpoint=$(sed -n 's/^[[:space:]]*Endpoint[[:space:]]*=[[:space:]]*//p' ${cfg.qbittorrent.wireguardConfigFile} | head -n1)
    host=''${endpoint%:*}
    host=''${host#[}
    host=''${host%]}
    for _ in $(seq 1 90); do
      if ping -c 1 -W 2 "$host" >/dev/null 2>&1; then
        exit 0
      fi
      sleep 2
    done
    echo "wireguard endpoint $host is still unreachable" >&2
    exit 1
  '';
  hasVpnConfinement = options ? vpnNamespaces;
  vpn =
    if hasVpnConfinement then
      config.vpnNamespaces.proton
    else
      {
        namespaceAddress = "127.0.0.1";
        bridgeAddress = "127.0.0.1";
      };
  port = 8080;
in
{
  config = lib.mkIf cfg.qbittorrent.enable (
    lib.mkMerge [
      (setup.useSecrets "qbittorrent")
      {
        assertions = [
          {
            assertion = hasVpnConfinement;
            message = "modules.services.qbittorrent needs the VPN-Confinement nixos module imported by the host flake";
          }
        ];

        services.qbittorrent = {
          enable = true;
          webuiPort = port;
          serverConfig = {
            LegalNotice.Accepted = true;
            BitTorrent.Session.DefaultSavePath = "${cfg.media.dir}/downloads";
            Preferences.WebUI = {
              ReverseProxySupportEnabled = true;
              TrustedReverseProxiesList = vpn.bridgeAddress;
            };
          };
        };
        users.users.qbittorrent.extraGroups = [ "media" ];
        modules.services.media.enable = true;

        systemd.services.qbittorrent.serviceConfig = {
          UMask = lib.mkForce "0002";
          LoadCredential = [
            "admin-username:${setup.runDir}/admin-username"
            "admin-password-pbkdf2:${setup.runDir}/admin-password-pbkdf2"
          ];
          ExecStartPre = lib.mkAfter [ setCredentials ];
        };

        modules.services.caddy.hosts.qbittorrent = {
          host = vpn.namespaceAddress;
          inherit port;
        };
      }
      (lib.optionalAttrs hasVpnConfinement {
        vpnNamespaces.proton = {
          enable = true;
          wireguardConfigFile = cfg.qbittorrent.wireguardConfigFile;
          portMappings = [
            {
              from = port;
              to = port;
            }
          ];
        };

        systemd.services.proton.serviceConfig.ExecStartPre = [ waitForEndpoint ];

        systemd.services.qbittorrent.vpnConfinement = {
          enable = true;
          vpnNamespace = "proton";
        };
      })
    ]
  );
}
