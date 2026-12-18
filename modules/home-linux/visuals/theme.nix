{
  config,
  lib,
  pkgs,
  ...
}: {
  options = {
    visuals.theme.enable = lib.mkEnableOption "enable custom theming";
    visuals.wallpaper.enable = lib.mkEnableOption "enable wallpaper";
  };

  config = lib.mkIf config.visuals.theme.enable (
    lib.mkMerge [
      (lib.mkIf config.visuals.wallpaper.enable {
        stylix.image = ./wallpaper.png;
      })
      {
        stylix = {
          enable = true;
          autoEnable = true;
          # Stylix master still declares 26.11 while unstable is 27.05; drop
          # this once stylix/release.nix catches up.
          enableReleaseChecks = false;
          overlays.enable = false;
          targets = {
            zed.enable = false;
            vscode.enable = false;
            vesktop.enable = false;
            firefox.profileNames = ["default"];
            zen-browser.enable = false;
            # Work around Stylix writing the deprecated programs.rofi.font option.
            rofi.fonts.enable = false;
          };

          base16Scheme = "${pkgs.base16-schemes}/share/themes/catppuccin-mocha.yaml";
          polarity = "dark";

          fonts = {
            monospace = {
              package = pkgs.nerd-fonts.zed-mono;
              name = "ZedMono NFM";
            };
          };
        };

        programs.rofi.settings.font = lib.mkIf config.stylix.targets.rofi.enable (
          "${config.stylix.fonts.monospace.name} ${toString config.stylix.fonts.sizes.popups}"
        );

        gtk.gtk4.theme = lib.mkDefault config.gtk.theme;

        home.pointerCursor = {
          enable = true;
          name = "Posy_Cursor_Black";
          package = pkgs.posy-cursors;
          size = 64;
          gtk.enable = true;
          x11.enable = true;
        };

        home.packages = with pkgs; [
          gnomeExtensions.user-themes
          dconf
          # … other extensions
        ];

        dconf.enable = lib.mkForce true;
        dconf.settings = {
          "org/gnome/shell" = {
            enabled-extensions = [
              "user-theme@gnome-shell-extensions.gcampax.github.com"
            ];
          };
        };
      }
    ]
  );
}
