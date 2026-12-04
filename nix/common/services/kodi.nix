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
  user = config.users.users.kodi;
  hdmi = "vc4hdmi0";
  rendererPort = 1580;

  kodiPkgs = pkgs.kodi-wayland.packages;
  subsonic = kodiPkgs.buildKodiAddon rec {
    pname = "subsonic";
    namespace = "plugin.audio.subsonic";
    version = "3.0.2";
    src = pkgs.fetchFromGitHub {
      owner = "warwickh";
      repo = "plugin.audio.subsonic";
      rev = "v${version}";
      hash = "sha256-tVrjRuTpVDIrZn+2gggYmwGaVrfX7OodksZsAs+TJcY=";
    };
  };
  addons = kodiPkgs.requiredKodiAddons [
    kodiPkgs.jellycon
    subsonic
  ];
  kodiEnv = pkgs.kodi-wayland.withPackages (_: addons);
  manifestEntries = lib.concatMapStrings (a: "<addon>${a.namespace}</addon>") (
    lib.filter (a: a ? namespace) addons
  );
  kodi = pkgs.runCommand "kodi-tv" { } ''
    mkdir -p $out/bin $out/share/kodi/system
    for f in ${kodiEnv}/share/kodi/*; do
      [ "$(basename "$f")" = system ] || ln -s "$f" $out/share/kodi/
    done
    ln -s ${kodiEnv}/share/kodi/system/* $out/share/kodi/system/
    rm $out/share/kodi/system/addon-manifest.xml
    sed 's|</addons>|${manifestEntries}</addons>|' \
      ${kodiEnv}/share/kodi/system/addon-manifest.xml > $out/share/kodi/system/addon-manifest.xml
    sed "s|${kodiEnv}/share/kodi|$out/share/kodi|g" ${kodiEnv}/bin/kodi-standalone > $out/bin/kodi-standalone
    chmod +x $out/bin/kodi-standalone
  '';

  icon = addon: "${addon}${kodiPkgs.addonDir}/${addon.namespace}/icon.png";
  favourites = pkgs.writeText "favourites.xml" ''
    <favourites>
        <favourite name="Jellyfin" thumb="${icon kodiPkgs.jellycon}">ActivateWindow(10025,&quot;plugin://plugin.video.jellycon/&quot;,return)</favourite>
        <favourite name="Navidrome" thumb="${icon subsonic}">ActivateWindow(10502,&quot;plugin://plugin.audio.subsonic/&quot;,return)</favourite>
    </favourites>
  '';
  guisettings = {
    "lookandfeel.startupwindow" = "10060";
    "services.devicename" = cfg.kodi.name;
    "services.zeroconf" = "true";
    "services.upnp" = "true";
    "services.upnpserver" = "false";
    "services.upnprenderer" = "true";
    "audiooutput.audiodevice" = "ALSA:hdmi:CARD=${hdmi},DEV=0";
  };
in
{
  config = lib.mkIf cfg.kodi.enable (
    lib.mkMerge [
      {
        users.users.kodi = {
          isNormalUser = true;
          home = "/var/lib/kodi";
          createHome = true;
          extraGroups = [
            "audio"
            "input"
            "video"
          ];
        };

        services.cage = {
          enable = true;
          user = "kodi";
          program = "${kodi}/bin/kodi-standalone";
          environment.WLR_LIBINPUT_NO_DEVICES = "1";
        };

        systemd.services."cage-tty1" = {
          after = [ "network-online.target" ];
          wants = [ "network-online.target" ];
          serviceConfig = {
            Restart = "always";
            TimeoutStopSec = "10s";
          };
        };

        systemd.services.kodi-setup = {
          description = "Seed Kodi with the tv menu, casting receiver and media server settings";
          wantedBy = [ "cage-tty1.service" ];
          before = [ "cage-tty1.service" ];
          after = [ "network-online.target" ];
          wants = [ "network-online.target" ];
          path = [
            pkgs.jq
            pkgs.coreutils
            pkgs.xmlstarlet
          ];
          serviceConfig = {
            Type = "oneshot";
            EnvironmentFile = "-${config.variables.global.secretsFile}";
            UMask = "0077";
          };
          script = ''
            data=${user.home}/.kodi/userdata
            jellycon=$data/addon_data/plugin.video.jellycon
            subsonic=$data/addon_data/plugin.audio.subsonic
            install -d -o kodi -g ${user.group} ${user.home}/.kodi "$data" "$data/addon_data" "$jellycon" "$subsonic"

            put() { install -o kodi -g ${user.group} -m 0600 /dev/stdin "$1"; }
            seed() { [ -e "$1" ] || put "$1"; }
            esc() { jq -rn --arg v "$1" '$v | @html'; }

            put "$data/favourites.xml" < ${favourites}

            gui=$data/guisettings.xml
            upnp=$data/upnpserver.xml
            echo '<settings version="2"></settings>' | seed "$gui"
            echo '<upnpserver></upnpserver>' | seed "$upnp"
            setting() {
              xmlstarlet ed -L -d "/settings/setting[@id='$1']" \
                -s /settings -t elem -n new -v "$2" \
                -i //new -t attr -n id -v "$1" \
                -r //new -v setting "$gui"
            }
            ${lib.concatStrings (
              lib.mapAttrsToList (
                id: value: "setting ${lib.escapeShellArg id} ${lib.escapeShellArg value}\n"
              ) guisettings
            )}
            xmlstarlet ed -L -d /upnpserver/PortRenderer \
              -s /upnpserver -t elem -n PortRenderer -v ${toString rendererPort} "$upnp"
            chown kodi:${user.group} "$gui" "$upnp"
            chmod 0600 "$gui" "$upnp"

            if [ -z "''${ADMIN_USERNAME:-}" ] || [ -z "''${ADMIN_PASSWORD:-}" ]; then
              exit 0
            fi
            name=$(esc "$ADMIN_USERNAME")
          ''
          + lib.optionalString cfg.navidrome.enable ''
            seed "$subsonic/settings.xml" <<EOF
            <settings version="2">
                <setting id="subsonic_url">http://127.0.0.1</setting>
                <setting id="port">${toString config.services.navidrome.settings.Port}</setting>
                <setting id="username">$name</setting>
                <setting id="password">$(esc "$ADMIN_PASSWORD")</setting>
            </settings>
            EOF
          ''
          + lib.optionalString cfg.jellyfin.enable ''
            seed "$jellycon/settings.xml" <<EOF
            <settings version="2">
                <setting id="server_address">http://127.0.0.1:8096</setting>
                <setting id="username">$name</setting>
                <setting id="deviceName">$(esc "${cfg.kodi.name}")</setting>
            </settings>
            EOF
          '';
        };

        networking.firewall = {
          allowedTCPPorts = [ rendererPort ];
          allowedUDPPorts = [ 1900 ];
        };

        hardware.graphics.enable = true;
        environment.systemPackages = [ pkgs.libcec ];
      }
      (lib.mkIf cfg.jellyfin.enable (
        setup.mkSetup "kodi-jellycon" {
          service = "jellyfin";
          script = ''
            j=http://127.0.0.1:8096
            client='MediaBrowser Client="Kodi JellyCon", Device="${cfg.kodi.name}", DeviceId="kodi-tv", Version="1.0"'
            dir=${user.home}/.kodi/userdata/addon_data/plugin.video.jellycon
            for d in ${user.home}/.kodi ${user.home}/.kodi/userdata ${user.home}/.kodi/userdata/addon_data "$dir"; do
              install -d -o kodi -g ${user.group} "$d"
            done
            wait_json "$j/System/Info/Public" '.Id and .Version'

            if [ -s "$dir/auth.json" ]; then
              token=$(jq -r --arg u "$ADMIN_USERNAME" '.[$u].token // empty' "$dir/auth.json")
              if [ -n "$token" ] && curl -fsS -o /dev/null -H "Authorization: $client, Token=\"$token\"" "$j/Users/Me"; then
                exit 0
              fi
            fi

            json -X POST "$j/Users/AuthenticateByName" -H "Authorization: $client" \
              --data "$(jq -n --arg u "$ADMIN_USERNAME" --arg p "$ADMIN_PASSWORD" '{Username: $u, Pw: $p}')" \
              | jq --arg u "$ADMIN_USERNAME" '{($u): {user_id: .User.Id, token: .AccessToken}}' \
              | install -o kodi -g ${user.group} -m 0600 /dev/stdin "$dir/auth.json"
          '';
        }
      ))
      (lib.optionalAttrs (options.hardware ? raspberry-pi) {
        hardware.raspberry-pi.configtxt = {
          settings.all.hdmi_enable_4kp60 = true;
          deviceTreeOverlays.all = [ { vc4-kms-v3d.cma-512 = true; } ];
        };
      })
    ]
  );
}
