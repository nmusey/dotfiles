{
  config,
  pkgs,
  lib,
  inputs,
  ...
}:
{
  imports = [
    ../../common/options.nix
    ./restart.nix
    ./storage.nix
    ./ssd-watch.nix
  ];

  config = {
    networking.hostName = "homelab";
    networking.nameservers = [
      "192.168.0.101"
      "9.9.9.9"
      "94.140.14.140"
    ];
    variables.global.username = "nick";
    variables.global.secretsFile = "/etc/homelab/homelab.env";

    presets.server = true;
    modules.base.boot.enable = false;
    modules.dev.godot.enable = false;
    modules.dev.unity.enable = false;
    modules.services = {
      adguard.enable = true;
      audiobookshelf.enable = true;
      aurral.enable = true;
      autopulse.enable = true;
      bazarr.enable = true;
      calibre.enable = true;
      caddy = {
        enable = true;
        address = "192.168.0.101";
        ipHost = "adguard";
        domain = "musey.casa";
        dnsProvider = "namecheap";
        landingPage = ./static;
      };
      docker.enable = false;
      droppedneedle.enable = true;
      forgejo.enable = true;
      homeassistant.enable = true;
      immich.enable = true;
      jellyfin.enable = true;
      kodi = {
        enable = true;
        moonlight.host = "tower";
      };
      kosync.enable = true;
      lidarr.enable = true;
      maintainerr.enable = true;
      miniflux.enable = true;
      musicassistant.enable = true;
      navidrome.enable = true;
      paperless.enable = true;
      postgres.enable = true;
      prowlarr.enable = true;
      qbittorrent = {
        enable = true;
        wireguardConfigFile = "/etc/homelab/proton.conf";
      };
      radarr.enable = true;
      readeck.enable = true;
      searxng.enable = true;
      seerr.enable = true;
      sonarr.enable = true;
      sync.enable = true;
      tailscale = {
        enable = true;
        advertiseRoutes = [ "192.168.0.101/32" ];
      };
      valkey.enable = true;
    };

    fileSystems."/" = {
      device = "/dev/disk/by-label/NIXOS_SD";
      fsType = "ext4";
    };

    fileSystems."/boot/firmware" = {
      device = "/dev/disk/by-label/FIRMWARE";
      fsType = "vfat";
      options = [
        "nofail"
        "umask=0077"
      ];
    };

    services.avahi = {
      enable = true;
      nssmdns4 = true;
      settings.publish = {
        disable-publishing = false;
        publish-addresses = true;
      };
    };

    boot.kernelPackages = pkgs.linuxPackages;
    boot.loader.grub.enable = false;
    boot.loader.generic-extlinux-compatible.enable = true;
    hardware.raspberry-pi.firmware = {
      enable = true;
      uboot = {
        enable = true;
        package = pkgs.ubootRaspberryPi4_64bit;
      };
    };
    boot.supportedFilesystems.zfs = false;
    systemd.coredump.settings.Coredump = {
      Storage = "none";
      ProcessSizeMax = 0;
    };

    users.users.${config.variables.global.username}.openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICKmxw4WI7k418uf4nOfps7+CZK9nxG/bM245a4309mK nick@nixos"
    ];
    services.flatpak.enable = lib.mkForce false;
    system.autoUpgrade.enable = lib.mkForce false;
    security.sudo.wheelNeedsPassword = false;
    nix.settings.trusted-users = [
      "root"
      "@wheel"
    ];

    environment.sessionVariables = {
      # HOST_SPECIFIC = "value";
    };

    system.stateVersion = lib.mkForce "25.05";
  };
}
