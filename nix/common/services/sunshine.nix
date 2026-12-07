{
  config,
  lib,
  pkgs,
  ...
}:
let
  steam = lib.getExe config.programs.steam.package;
  setsid = "${pkgs.util-linux}/bin/setsid";
  tcpPorts = [
    47984
    47989
    47990
    48010
  ];
  udpPorts = [
    47998
    47999
    48000
    48002
    48010
  ];
in
{
  config = lib.mkIf config.modules.services.sunshine.enable {
    services.sunshine = {
      enable = true;
      package = pkgs.sunshine.override { cudaSupport = config.modules.base.nvidia.enable; };
      settings.address_family = "both";
      autoStart = true;
      capSysAdmin = true;
      openFirewall = true;
      applications.apps = [
        {
          name = "Desktop";
          image-path = "desktop.png";
        }
        {
          name = "Steam Big Picture";
          image-path = "steam.png";
          detached = [ "${setsid} ${steam} steam://open/bigpicture" ];
          prep-cmd = [
            {
              do = "";
              undo = "${setsid} ${steam} steam://close/bigpicture";
            }
          ];
          auto-detach = "true";
        }
        {
          name = "Retro";
          cmd = lib.getExe pkgs.es-de;
        }
      ];
    };

    modules.services.nordvpn.allowlist.ports =
      map (port: { inherit port; }) tcpPorts
      ++ map (port: {
        inherit port;
        protocol = "UDP";
      }) udpPorts;
  };
}
