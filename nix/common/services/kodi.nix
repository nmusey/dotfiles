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
    kodiPkgs.jellyfin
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

  moonlight = cfg.kodi.moonlight;
  gaming = moonlight.host != null;
  bluetoothctl = "${pkgs.bluez}/bin/bluetoothctl";

  systemctl = "${config.systemd.package}/bin/systemctl";

  streamGames = pkgs.writeShellScript "moonlight-tv" ''
    case "$1" in
    ${lib.concatStrings (
      lib.mapAttrsToList (id: app: "  ${lib.escapeShellArg id}) app=${lib.escapeShellArg app} ;;\n") moonlight.apps
    )}  *) echo "no Sunshine app for $1" >&2; exit 1 ;;
    esac
    for connector in /sys/class/drm/card*-HDMI-A-1; do
      card=''${connector##*/}
      card=''${card%%-*}
    done
    if [ -n "''${card:-}" ] && [ -e "/dev/dri/$card" ]; then
      printf '{"device": "/dev/dri/%s"}' "$card" > "$RUNTIME_DIRECTORY/eglfs.json"
      export QT_QPA_EGLFS_KMS_CONFIG="$RUNTIME_DIRECTORY/eglfs.json"
      export SDL_KMSDRM_DEVICE_INDEX=''${card#card}
    fi
    exec ${lib.getExe pkgs.moonlight-qt} --1080 --fps 60 --bitrate 20000 --video-codec H.264 --quit-after \
      stream ${lib.escapeShellArg moonlight.host} "$app"
  '';

  pairController = pkgs.writeText "pair-controller.py" ''
    import re
    import subprocess
    import time

    import xbmcgui

    BT = "${bluetoothctl}"
    WINDOW = 45
    TITLE = "Pair controller"
    NAMES = re.compile(r"controller|gamepad|joy-?con|xbox|dualsense|dualshock|8bitdo", re.I)


    def ctl(*args, timeout=10):
        try:
            return subprocess.run([BT, *args], capture_output=True, text=True, timeout=timeout).stdout
        except subprocess.TimeoutExpired as e:
            out = e.stdout or b""
            return out.decode(errors="replace") if isinstance(out, bytes) else out


    def info(mac):
        return dict(re.findall(r"^\s+(\w[\w ]*): (.*)$", ctl("info", mac), re.M))


    def find(progress):
        seen = set()
        start = time.time()
        while time.time() - start < WINDOW and not progress.iscanceled():
            progress.update(int(100 * (time.time() - start) / WINDOW), "Hold the controller's pairing button")
            for mac in re.findall(r"^Device (\S+)", ctl("devices"), re.M):
                if mac in seen:
                    continue
                fields = info(mac)
                name = fields.get("Name")
                if fields.get("Paired") == "yes":
                    seen.add(mac)
                elif fields.get("Icon") == "input-gaming" or (name and NAMES.search(name)):
                    return mac, name or mac
                elif name:
                    seen.add(mac)
            time.sleep(1)
        return None


    def main():
        dialog = xbmcgui.Dialog()
        progress = xbmcgui.DialogProgress()
        progress.create(TITLE, "Hold the controller's pairing button")
        ctl("power", "on")
        scan = subprocess.Popen(
            [BT, "--timeout", str(WINDOW), "scan", "on"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        try:
            found = find(progress)
        finally:
            scan.terminate()
            scan.wait()

        if not found:
            cancelled = progress.iscanceled()
            progress.close()
            if not cancelled:
                dialog.ok(TITLE, "No controller found. Put it in pairing mode and try again.")
            return

        mac, name = found
        progress.update(100, f"Pairing {name}...")
        out = ctl("pair", mac, timeout=30)
        paired = info(mac).get("Paired") == "yes"
        if paired:
            ctl("trust", mac)
            ctl("connect", mac, timeout=15)
        progress.close()
        if paired:
            dialog.notification(TITLE, f"{name} paired", xbmcgui.NOTIFICATION_INFO, 5000)
        else:
            dialog.ok(TITLE, f"Pairing {name} failed.[CR]{out.strip()[-300:]}")


    main()
  '';

  icon = addon: "${addon}${kodiPkgs.addonDir}/${addon.namespace}/icon.png";
  favourites = pkgs.writeText "favourites.xml" ''
    <favourites>
        <favourite name="Movies" thumb="DefaultMovies.png">ActivateWindow(10025,&quot;videodb://movies/titles/&quot;,return)</favourite>
        <favourite name="TV Shows" thumb="DefaultTVShows.png">ActivateWindow(10025,&quot;videodb://tvshows/titles/&quot;,return)</favourite>
        <favourite name="Navidrome" thumb="${icon subsonic}">ActivateWindow(10502,&quot;plugin://plugin.audio.subsonic/&quot;,return)</favourite>
    ${lib.optionalString gaming ''
${lib.concatStrings (
        lib.mapAttrsToList (id: app: ''
          <favourite name="${lib.escapeXML app}" thumb="DefaultAddonGame.png">System.Exec(${systemctl} --no-block start moonlight-tv@${id}.service)</favourite>
        '') moonlight.apps
      )}    <favourite name="Pair controller" thumb="DefaultAddonPeripheral.png">RunScript(${pairController})</favourite>
    ''}</favourites>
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
            jellyfin=$data/addon_data/plugin.video.jellyfin
            subsonic=$data/addon_data/plugin.audio.subsonic
            install -d -o kodi -g ${user.group} ${user.home}/.kodi "$data" "$data/addon_data" "$jellyfin" "$subsonic"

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
            seed "$jellyfin/settings.xml" <<EOF
            <settings version="2">
                <setting id="username">$name</setting>
                <setting id="deviceNameOpt">true</setting>
                <setting id="deviceName">$(esc "${cfg.kodi.name}")</setting>
                <setting id="useDirectPaths">0</setting>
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
      (lib.mkIf gaming {
        hardware.bluetooth = {
          enable = true;
          powerOnBoot = true;
          settings.General = {
            FastConnectable = true;
            JustWorksRepairing = "always";
          };
        };
        environment.systemPackages = [ pkgs.moonlight-qt ];

        systemd.services."moonlight-tv@" = {
          description = "Moonlight game stream on the tv console, in place of Kodi";
          conflicts = [
            "cage-tty1.service"
            "getty@tty1.service"
          ];
          after = [
            "cage-tty1.service"
            "systemd-logind.service"
          ];
          wants = [ "systemd-logind.service" ];
          restartIfChanged = false;
          environment = {
            QT_QPA_PLATFORM = "eglfs";
            SDL_AUDIODRIVER = "alsa";
            AUDIODEV = "hdmi:CARD=${hdmi},DEV=0";
          };
          serviceConfig = {
            ExecStart = "${streamGames} %i";
            ExecStopPost = "+${systemctl} --no-block start cage-tty1.service";
            User = "kodi";
            PAMName = "cage";
            RuntimeDirectory = "moonlight-tv";
            UtmpIdentifier = "%n";
            UtmpMode = "user";
            TTYPath = "/dev/tty1";
            TTYReset = "yes";
            TTYVHangup = "yes";
            TTYVTDisallocate = "yes";
            StandardInput = "tty-fail";
            StandardOutput = "journal";
            StandardError = "journal";
          };
        };

        security.polkit.extraConfig = ''
          polkit.addRule(function(action, subject) {
            if (action.id == "org.freedesktop.systemd1.manage-units"
                && action.lookup("unit").indexOf("moonlight-tv@") == 0
                && action.lookup("verb") == "start"
                && subject.user == "kodi") {
              return polkit.Result.YES;
            }
          });
        '';
      })
      (lib.mkIf cfg.jellyfin.enable (
        setup.mkSetup "kodi-jellyfin" {
          service = "jellyfin";
          script = ''
            j=http://127.0.0.1:8096
            client='MediaBrowser Client="Kodi", Device="${cfg.kodi.name}", DeviceId="kodi-tv", Version="${kodiPkgs.jellyfin.version}"'
            dir=${user.home}/.kodi/userdata/addon_data/plugin.video.jellyfin
            for d in ${user.home}/.kodi ${user.home}/.kodi/userdata ${user.home}/.kodi/userdata/addon_data "$dir"; do
              install -d -o kodi -g ${user.group} "$d"
            done
            printf kodi-tv | install -o kodi -g ${user.group} -m 0600 /dev/stdin "$dir/jellyfin_guid"
            wait_json "$j/System/Info/Public" '.Id and .Version'

            if [ -s "$dir/data.json" ]; then
              token=$(jq -r '.Servers[0].AccessToken // empty' "$dir/data.json")
              if [ -n "$token" ] && curl -fsS -o /dev/null -H "Authorization: $client, Token=\"$token\"" "$j/Users/Me"; then
                exit 0
              fi
            fi

            info=$(json "$j/System/Info/Public")
            json -X POST "$j/Users/AuthenticateByName" -H "Authorization: $client" \
              --data "$(jq -n --arg u "$ADMIN_USERNAME" --arg p "$ADMIN_PASSWORD" '{Username: $u, Pw: $p}')" \
              | jq --argjson info "$info" --arg j "$j" '{Servers: [{
                  Id: $info.Id,
                  Name: $info.ServerName,
                  address: $j,
                  UserId: .User.Id,
                  AccessToken: .AccessToken,
                  DateLastAccessed: (now | strftime("%Y-%m-%dT%H:%M:%SZ"))
                }]}' \
              | install -o kodi -g ${user.group} -m 0600 /dev/stdin "$dir/data.json"
          '';
        }
      ))
      (lib.mkIf cfg.jellyfin.enable {
        systemd.services.kodi-jellyfin-setup = {
          wantedBy = [ "cage-tty1.service" ];
          before = [ "cage-tty1.service" ];
        };
      })
      (lib.optionalAttrs (options.hardware ? raspberry-pi) {
        boot.kernelParams = [ "video=HDMI-A-1:1920x1080@60" ];
        hardware.raspberry-pi.configtxt = {
          settings.all.hdmi_enable_4kp60 = true;
          deviceTreeOverlays.all = [ { vc4-kms-v3d.cma-256 = true; } ];
        };
      })
    ]
  );
}
