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
        # Downloaded Java runtimes need libXi for AWT/ImageIO (Xaero's maps).
        runtimeDependencies =
          old.runtimeDependencies
          + lib.optionalString pkgs.stdenv.hostPlatform.isLinux (
            ":" + lib.makeLibraryPath [pkgs.libxi]
          );
      }))
    ];
  };
}
