{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
{
  imports = [
    ../../common/options.nix
  ];

  config = {
    networking.hostName = "tower";
    variables.global.username = "nick";

    presets.personal = true; 
    modules.base.nvidia.enable = true;
    modules.services.sunshine.enable = true;
    services.sunshine.settings.output_name = 1;
    services.avahi.settings.server.allow-interfaces = [ "enp38s0" ];

    environment.systemPackages = with pkgs; [
      es-de
      (retroarch.withCores (
        c: with c; [
          nestopia
          snes9x
          genesis-plus-gx
          mgba
          mupen64plus
          beetle-psx-hw
        ]
      ))
      dolphin-emu
      pcsx2
      ppsspp
    ];
    environment.pathsToLink = [ "/lib/retroarch" ];
    services.tailscale.extraSetFlags = [ "--accept-routes" ];

    boot.binfmt.emulatedSystems = [ "aarch64-linux" ];
    environment.variables = {
      QT_QPA_PLATFORM = "wayland;xcb";
      WLR_NO_HARDWARE_CURSORS = "1";
      NIXOS_OZONE_WL = "1";
    };

    boot.kernelModules = [
      "i2c-dev"
      "i2c-piix4"
    ];

    users.users.${config.variables.global.username}.extraGroups = [ "dialout" ];
    services.udev.extraRules = ''
      SUBSYSTEM=="tty", ATTRS{idVendor}=="303a", MODE="0660", GROUP="dialout"
    '';
    networking.modemmanager.enable = false;

    systemd.services.minidlna.wantedBy = lib.mkForce [ ];

    networking.firewall.extraCommands = ''
      iptables -A nixos-fw -s 192.168.0.0/24 -p udp -m multiport --sports 8134,54982,48123,39001,44044,59678 -j nixos-fw-accept
    '';

    fileSystems."/data" = {
      device = "/dev/disk/by-uuid/e84257a9-d2f0-47c3-9f1f-79dbd375f147";
      fsType = "ext4";
      options = [ "nofail" ];
    };

    systemd.tmpfiles.rules = [
      "d /data 0755 ${config.variables.global.username} users -"
    ];

    fileSystems."/ssd" = {
      device = "/dev/disk/by-uuid/880CA3F60CA3DE06";
      fsType = "ntfs-3g";
      options = [ "nofail" "uid=1000" "gid=100" "umask=022" ];
    };
  };
}
