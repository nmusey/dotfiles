{
  config,
  pkgs,
  lib,
  ...
}:
{
  config = lib.mkIf config.modules.base.networking.enable {
    networking = {
      networkmanager = {
        enable = true;
        wifi.macAddress = "permanent";
        wifi.scanRandMacAddress = false;
        wifi.powersave = false;
      };

      wireless.enable = true;
    };

    boot.kernelModules = [ "iwlwifi" ];
    hardware.firmware = [
      pkgs.linux-firmware
    ];

    time.timeZone = "America/Vancouver";
    i18n.defaultLocale = "en_CA.UTF-8";
  };
}
