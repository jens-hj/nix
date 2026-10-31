{
  pkgs,
  lib,
  config,
  ...
}: {
  options = {
    games.minecraft.enable = lib.mkEnableOption "Enable minecraft";
  };

  config = lib.mkIf config.games.minecraft.enable {
    home.packages = with pkgs; [
      (modrinth-app.overrideAttrs (old: {
        # Downloaded Java runtimes need these X11 libraries for AWT/ImageIO
        # (Xaero's maps), even when Minecraft itself uses Wayland.
        runtimeDependencies =
          old.runtimeDependencies
          + lib.optionalString pkgs.stdenv.hostPlatform.isLinux (
            ":" + lib.makeLibraryPath [pkgs.libxi pkgs.libxrender pkgs.libxtst]
          );
      }))
    ];
  };
}
