{
  config,
  lib,
  pkgs,
  ...
}:
{
  config = lib.mkIf config.modules.base.localai.enable {
    environment.systemPackages = with pkgs; [
      open-webui
    ];

    services.ollama = {
      enable = true;
      package = if config.modules.base.nvidia.enable then pkgs.ollama-cuda else pkgs.ollama;
    };
  };
}
