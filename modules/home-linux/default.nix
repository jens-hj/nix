{
  config,
  lib,
  ...
}: {
  imports = [
    ./visuals/theme.nix
    ./desktop/waybar.nix
    ./desktop/noctalia.nix
    ./desktop/tuicommander.nix
    ./desktop/pastehop.nix
    ./desktop/yazi.nix
    ./desktop/cosmic-files.nix
    ./desktop/luciole.nix
    ./desktop/media-viewer.nix
    ./desktop/cams.nix
    ./games/horizon.nix

    # Craft apps
    ./craft
  ];

  options = {
    desktop.enable = lib.mkEnableOption "enables custom desktop environment";
  };

  config = lib.mkMerge [
    (lib.mkIf config.base.enable {
      visuals.theme.enable = lib.mkDefault true;
    })

    (lib.mkIf config.desktop.enable {
      # desktop.waybar.enable = lib.mkDefault true;
      desktop.noctalia.enable = lib.mkDefault true;
      # TODO: add niri module here
    })
  ];
}
