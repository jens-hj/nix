{
  config,
  lib,
  inputs,
  pkgs,
  ...
}: let
  cfg = config.desktop.luciole;
  package = config.programs.luciole.package;
  desktopId = "dev.noctalia.luciole.desktop";

  # Shadow Nautilus' launcher entry with a NoDisplay copy so launchers show
  # Luciole for "files", while Nautilus itself stays installed.
  hiddenNautilusEntry = pkgs.runCommand "org.gnome.Nautilus.desktop" {} ''
    sed '/^\[Desktop Entry\]$/a NoDisplay=true' \
      ${pkgs.nautilus}/share/applications/org.gnome.Nautilus.desktop > $out
  '';
in {
  imports = [inputs.luciole.homeModules.default];

  options.desktop.luciole.enable = lib.mkEnableOption "Luciole as the file manager and file picker";

  config = lib.mkIf cfg.enable {
    programs.luciole.enable = true;

    xdg.dataFile = {
      "applications/org.gnome.Nautilus.desktop".source = hiddenNautilusEntry;

      # Nautilus also claims org.freedesktop.FileManager1 ("show in folder").
      # A service file named after the bus name in the user data dir wins.
      "dbus-1/services/org.freedesktop.FileManager1.service".text = ''
        [D-BUS Service]
        Name=org.freedesktop.FileManager1
        Exec=${lib.getExe package} --file-manager-service
      '';
    };

    # Open/save dialogs: Luciole's portal backend, GTK only if it is missing.
    xdg.portal = {
      extraPortals = [package pkgs.xdg-desktop-portal-gtk];
      config.common."org.freedesktop.impl.portal.FileChooser" = ["luciole" "gtk"];
    };

    # Toolkits only ask the portal when told to; otherwise they draw their own
    # dialog. GTK_USE_PORTAL covers GTK 3 and Electron, GDK_DEBUG covers GTK 4.
    home.sessionVariables = {
      GTK_USE_PORTAL = "1";
      GDK_DEBUG = "portals";
    };
    qt = {
      qt5ctSettings.Appearance.standard_dialogs = lib.mkForce "xdgdesktopportal";
      qt6ctSettings.Appearance.standard_dialogs = lib.mkForce "xdgdesktopportal";
    };

    # mimeapps.list is left mutable because apps write their own defaults to
    # it, so set only the directory handler instead of managing the file.
    home.activation.lucioleDefault = lib.hm.dag.entryAfter ["writeBoundary"] ''
      run ${pkgs.xdg-utils}/bin/xdg-mime default ${desktopId} inode/directory
    '';
  };
}
