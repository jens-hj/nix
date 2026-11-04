{
  config,
  lib,
  pkgs,
  ...
}: {
  options.desktop.cosmic-files.enable = lib.mkEnableOption "COSMIC Files file manager";

  config = lib.mkIf config.desktop.cosmic-files.enable {
    home.packages = [pkgs.cosmic-files];
  };
}
