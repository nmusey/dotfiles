{
  config,
  pkgs,
  lib,
  ...
}:
{
  config = lib.mkIf config.modules.services.hyprland.enable {
    programs.hyprland = {
      enable = true;
      xwayland.enable = true;
    };

    services.displayManager.ly = {
      enable = true;
      settings = {
        animation = "matrix";
        session_log = "/var/log/ly-session.log";
      };
    };

    # ly drops to user before making ly-session.log so extra permissions are needed
    systemd.tmpfiles.rules = [
      "f /var/log/ly-session.log 0666 root root -"
    ];

    systemd.user.targets.hyprland-session = {
      description = "Hyprland compositor session";
      documentation = [ "man:systemd.special(7)" ];
      bindsTo = [ "graphical-session.target" ];
      wants = [ "graphical-session-pre.target" ];
      after = [ "graphical-session-pre.target" ];
    };

    systemd.packages = [ pkgs.hyprpolkitagent ];

    environment.systemPackages = with pkgs; [
      hyprpolkitagent
      hyprpaper
      hyprshot
      hyprshutdown
      grim
      slurp
      jq
      libnotify
      mako
      fuzzel
      bemoji
      waybar
      pywal16
      ghostty
      wl-clipboard
    ];

    xdg.portal = {
      enable = true;
      extraPortals = with pkgs; [
        xdg-desktop-portal-gtk
      ];

      config.common.default = [
        "hyprland"
        "gtk"
      ];
    };
  };
}
