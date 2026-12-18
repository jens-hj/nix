{
  config,
  lib,
  ...
}: let
  cfg = config.srv.t3code;
in {
  options.srv.t3code = {
    enable = lib.mkEnableOption ''
      a headless T3 Code server for the desktop app on another machine.
      Run `t3 pair` on this host to get a pairing token
    '';

    user = lib.mkOption {
      type = lib.types.str;
      default = "j";
      description = "User that runs the server; its home-manager config must import the home modules.";
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 3773;
      description = "Port of the HTTP/WebSocket server.";
    };

    openFirewall = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Open the server port in the firewall.";
    };
  };

  config = lib.mkIf cfg.enable {
    home-manager.users.${cfg.user}.editor.t3code = {
      enable = true;
      server = {
        enable = true;
        inherit (cfg) port;
      };
    };

    # Keep the user service running without a login session.
    users.users.${cfg.user}.linger = true;

    networking.firewall.allowedTCPPorts = lib.mkIf cfg.openFirewall [cfg.port];
  };
}
