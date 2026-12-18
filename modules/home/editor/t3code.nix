{
  config,
  lib,
  pkgs,
  inputs,
  ...
}: let
  cfg = config.editor.t3code;
  system = pkgs.stdenv.hostPlatform.system;

  basePackage =
    {
      nixpkgs = pkgs.t3code;
      stable = inputs.t3code.packages.${system}.t3-code;
      nightly = inputs.t3code.packages.${system}.t3-code-nightly;
    }
    .${
      cfg.channel
    };

  # --suffix, so a self-updating CLI in ~/.local/bin wins over the nix copy;
  # the nix copy is what the headless service falls back to.
  package =
    if cfg.extraPackages == []
    then basePackage
    else
      pkgs.symlinkJoin {
        name = "${basePackage.name}-wrapped";
        paths = [basePackage];
        nativeBuildInputs = [pkgs.makeWrapper];
        postBuild = ''
          for program in "$out/bin"/*; do
            wrapProgram "$program" --suffix PATH : ${lib.makeBinPath cfg.extraPackages}
          done
        '';
        inherit (basePackage) meta;
      };
in {
  options.editor.t3code = {
    enable = lib.mkEnableOption "T3 Code, a GUI for coding agents";

    channel = lib.mkOption {
      type = lib.types.enum ["nixpkgs" "stable" "nightly"];
      default = "nightly";
      description = ''
        Where the package comes from: `nixpkgs` is built from source and lags
        behind, `stable` and `nightly` are the upstream binaries from the
        t3code flake input.
      '';
    };

    extraPackages = lib.mkOption {
      type = lib.types.listOf lib.types.package;
      default = [];
      example = lib.literalExpression "[pkgs.claude-code pkgs.codex]";
      description = "Agent and VCS CLIs appended to T3 Code's PATH.";
    };

    catppuccin.enable =
      lib.mkEnableOption "a Catppuccin Mocha theme as the default theme"
      // {default = true;};

    server = {
      enable = lib.mkEnableOption ''
        the headless T3 Code server as a user service, for use from the
        desktop app or a browser on another machine. Pair with `t3 pair`.
        The host also needs the port opened and lingering for the user;
        `srv.t3code.enable` in the NixOS modules does all three
      '';

      port = lib.mkOption {
        type = lib.types.port;
        default = 3773;
        description = "Port of the HTTP/WebSocket server.";
      };

      lan = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Accept connections from the local network and tailnet.";
      };

      extraArgs = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [];
        example = ["--tailscale-serve"];
        description = "Extra arguments for `t3 serve`.";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    programs.t3code = {
      enable = true;
      inherit package;

      themes = lib.mkIf cfg.catppuccin.enable {
        catppuccin-mocha = {
          name = "Catppuccin Mocha";
          appearance = "dark";
          canvas = "#1e1e2e";
          accent = "#cba6f7";
          colors = {
            text = "#cdd6f4";
            sidebar = "#181825";
            terminalBackground = "#1e1e2e";
            terminalForeground = "#cdd6f4";
          };
        };
      };
      userSettings = lib.mkIf cfg.catppuccin.enable {
        defaultTheme = "catppuccin-mocha";
      };

      server = {
        inherit (cfg.server) enable;
        extraArgs =
          ["--port" (toString cfg.server.port)]
          ++ lib.optional cfg.server.lan "--lan"
          ++ cfg.server.extraArgs;
      };
    };

    # User services start with a bare PATH; agents need the user's tools.
    systemd.user.services.t3code.Service.Environment = lib.mkIf cfg.server.enable [
      "PATH=%h/.local/bin:/etc/profiles/per-user/%u/bin:/run/current-system/sw/bin"
    ];
  };
}
