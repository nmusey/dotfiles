{
  config,
  lib,
  pkgs,
  ...
}:
{
  config = lib.mkIf config.modules.base.user.enable {
    users.users.${config.variables.global.username} = {
      isNormalUser = true;
      shell = pkgs.zsh;
      extraGroups = [
        "wheel"
        "networkmanager"
        "audio"
        "video"
        "input"
        "srv"
      ];

      packages = with pkgs; [
        imagemagick
        unzip
        yazi
        hunspell
        hunspellDicts.en_US
        localsend
        fastfetch
        speedtest-cli
        progress
        file
        unrar
        dig
        (mpv.override { scripts = [ mpvScripts.mpris ]; })
        (if stdenv.hostPlatform.isx86_64 then ffmpeg-full.override { withUnfree = true; } else ffmpeg-full)
      ];
    };

    users.groups.srv = { };

    services.flatpak.enable = true;

    systemd.tmpfiles.rules = [
      "d /srv 0755 ${config.variables.global.username} srv -"
    ];
  };
}
