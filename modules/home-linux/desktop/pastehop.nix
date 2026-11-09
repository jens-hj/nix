{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.desktop.pastehop;
  pastehop = pkgs.callPackage ./pastehop-package.nix {};
  toml = pkgs.formats.toml {};
in {
  options.desktop.pastehop = {
    enable = lib.mkEnableOption "PasteHop: upload clipboard images to SSH hosts";

    host = lib.mkOption {
      type = lib.types.str;
      example = "user@devbox";
      description = "SSH target that `ph-clip` uploads the clipboard to.";
    };

    trustedHosts = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [cfg.host];
      defaultText = lib.literalExpression "[ config.desktop.pastehop.host ]";
      description = "SSH targets PasteHop is allowed to upload to (replaces `ph trust`).";
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [
      pastehop
      # Upload clipboard image and put the remote path on the clipboard, so a
      # normal paste in the terminal hands it to the remote agent.
      (pkgs.writeShellScriptBin "ph-clip" ''
        if out=$(${lib.getExe pastehop} attach --clipboard --host ${lib.escapeShellArg cfg.host} --print 2>&1); then
          printf '%s' "$out" | ${pkgs.wl-clipboard}/bin/wl-copy
          ${lib.getExe pkgs.libnotify} -a PasteHop -t 2000 "Uploaded" "$out"
        else
          ${lib.getExe pkgs.libnotify} -a PasteHop -u critical "Upload failed" "$out"
          exit 1
        fi
      '')
    ];

    xdg.configFile."pastehop/config.toml".source = toml.generate "pastehop-config.toml" {
      hosts = lib.genAttrs cfg.trustedHosts (_: {allowed = true;});
    };
  };
}
