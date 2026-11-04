{
  config,
  lib,
  pkgs,
  ...
}: let
  desktopId = "com.system76.CosmicFiles.desktop";

  # Shadow Nautilus' launcher entry with a NoDisplay copy so launchers show
  # COSMIC Files for "files", while Nautilus itself stays installed.
  hiddenNautilusEntry = pkgs.runCommand "org.gnome.Nautilus.desktop" {} ''
    sed '/^\[Desktop Entry\]$/a NoDisplay=true' \
      ${pkgs.nautilus}/share/applications/org.gnome.Nautilus.desktop > $out
  '';
in {
  options.desktop.cosmic-files.enable = lib.mkEnableOption "COSMIC Files as the default file manager";

  config = lib.mkIf config.desktop.cosmic-files.enable {
    home.packages = [pkgs.cosmic-files];

    xdg.dataFile."applications/org.gnome.Nautilus.desktop".source = hiddenNautilusEntry;

    # mimeapps.list is left mutable because apps write their own defaults to
    # it, so set only the directory handler instead of managing the file.
    home.activation.cosmicFilesDefault = lib.hm.dag.entryAfter ["writeBoundary"] ''
      run ${pkgs.xdg-utils}/bin/xdg-mime default ${desktopId} inode/directory
    '';
  };
}
