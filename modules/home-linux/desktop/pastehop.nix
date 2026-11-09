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

    remoteDir = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "/home/user/.cache/pastehop/uploads";
      description = "Absolute upload dir on trusted hosts, so pasted paths contain no `~`.";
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
        # Noctalia runs with its notification daemon disabled, so use its
        # internal notifications instead of notify-send.
        notify() { noctalia msg notification-show "PasteHop: $1" "$2" >/dev/null 2>&1 || true; }
        if out=$(${lib.getExe pastehop} attach --clipboard --host ${lib.escapeShellArg cfg.host} --print 2>&1); then
          printf '%s' "$out" | ${pkgs.wl-clipboard}/bin/wl-copy
          notify "Uploaded" "$out"
        else
          notify "Upload failed" "$out"
          exit 1
        fi
      '')
    ];

    xdg.configFile."pastehop/config.toml".source = toml.generate "pastehop-config.toml" {
      hosts = lib.genAttrs cfg.trustedHosts (_:
        {allowed = true;}
        // lib.optionalAttrs (cfg.remoteDir != null) {remote_dir = cfg.remoteDir;});
    };
  };
}
