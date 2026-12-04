{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.modules.services.nordvpn;

  allowlistCommands =
    map (p: "allowlist add port ${toString p.port} protocol ${p.protocol}") cfg.allowlist.ports
    ++ map (s: "allowlist add subnet ${s}") cfg.allowlist.subnets;
in
{
  config = lib.mkIf cfg.enable {
    users.users.${config.variables.global.username}.extraGroups = [ "nordvpn" ];

    services.nordvpn.enable = true;
    networking.firewall.checkReversePath = "loose";
    security.polkit.extraConfig = ''
      polkit.addRule(function(action, subject) {
        if (action.id.indexOf("org.freedesktop.resolve1.") === 0
            && subject.isInGroup("nordvpn")) {
          return polkit.Result.YES;
        }
      });
    '';

    systemd.services.nordvpn-allowlist = lib.mkIf (allowlistCommands != [ ]) {
      description = "Apply the NordVPN allowlist";
      wantedBy = [ "multi-user.target" ];
      wants = [ "nordvpnd.service" ];
      after = [ "nordvpnd.service" ];
      path = [ config.services.nordvpn.package ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        User = config.variables.global.username;
      };
      script = ''
        allow() {
          for _ in $(seq 30); do
            if out=$(nordvpn "$@" 2>&1); then
              return 0
            fi
            case "$out" in
              *"already"*) return 0 ;;
            esac
            sleep 1
          done
          echo "nordvpn $*: $out" >&2
          return 1
        }

        ${lib.concatMapStringsSep "\n" (c: "allow ${c}") allowlistCommands}
      '';
    };
  };
}
