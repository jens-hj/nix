{
  config,
  lib,
  pkgs,
  ...
}: {
  options.desktop.yazi.enable = lib.mkEnableOption "yazi file manager with drag-and-drop via ripdrag";

  config = lib.mkIf config.desktop.yazi.enable {
    programs.yazi = {
      enable = true;
      enableFishIntegration = true;
      # `y` opens yazi and cd's into the last directory on exit
      shellWrapperName = "y";
      extraPackages = [pkgs.ripdrag];
      keymap.mgr.prepend_keymap = [
        {
          on = "<C-g>";
          run = ''shell -- ripdrag --and-exit --all "$@"'';
          desc = "Drag selected files out";
        }
        {
          on = "<C-o>";
          run = ''shell -- ripdrag --target --and-exit | while read -r f; do cp -rn -- "''${f#file://}" .; done'';
          desc = "Drop files here (copy)";
        }
      ];
    };
  };
}
