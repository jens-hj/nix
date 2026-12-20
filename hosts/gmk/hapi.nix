{
  config,
  pkgs,
  ...
}: let
  hapi = pkgs.callPackage ./hapi-package.nix {};
  supervisedHub = pkgs.writeShellApplication {
    name = "hapi-hub-supervised";
    runtimeInputs = [pkgs.coreutils pkgs.glibc.getent pkgs.procps];
    text = ''
      export HAPI_HUB_BINARY=${hapi}/bin/hapi
      ${builtins.readFile ./hapi-hub-supervised.sh}
    '';
  };
  workers = pkgs.writeShellApplication {
    name = "hapi-workers";
    runtimeInputs = [pkgs.python3 hapi];
    text = ''
      export HAPI_WORKER_SKILL=${./hapi-worker/SKILL.md}
      exec python3 ${./hapi-orchestrator/scripts/hapi-workers.py} "$@"
    '';
  };
  environment = {
    HAPI_HOME = "${config.home.homeDirectory}/.hapi";
    HAPI_API_URL = "http://127.0.0.1:3006";
    HAPI_RUNNER_SUPERVISED = "1";
    HAPI_RELAY_FORCE_TCP = "true";
    SSL_CERT_FILE = "/etc/ssl/certs/ca-certificates.crt";
    NODE_EXTRA_CA_CERTS = "/etc/ssl/certs/ca-certificates.crt";
    PATH = "${config.home.homeDirectory}/.local/bin:/etc/profiles/per-user/gmk/bin:/run/current-system/sw/bin";
  };
in {
  home.packages = [hapi workers];
  home.file.".claude/skills/hapi-orchestrator".source = ./hapi-orchestrator;
  home.file.".codex/skills/hapi-orchestrator".source = ./hapi-orchestrator;
  home.file.".claude/skills/hapi-worker".source = ./hapi-worker;
  home.file.".codex/skills/hapi-worker".source = ./hapi-worker;
  systemd.user.services.hapi-hub = {
    Unit = {
      Description = "HAPI hub with authenticated remote relay";
      After = ["network.target"];
    };
    Service = {
      ExecStart = "${supervisedHub}/bin/hapi-hub-supervised";
      Environment = pkgs.lib.mapAttrsToList (name: value: "${name}=${value}") environment;
      WorkingDirectory = config.home.homeDirectory;
      UMask = "0077";
      Restart = "always";
      RestartSec = 5;
    };
    Install.WantedBy = ["default.target"];
  };
  systemd.user.services.hapi-runner = {
    Unit = {
      Description = "HAPI remote session runner";
      After = ["network.target" "hapi-hub.service"];
      Wants = ["hapi-hub.service"];
    };
    Service = {
      ExecStart = "${hapi}/bin/hapi runner start-sync --workspace-root ${config.home.homeDirectory}/repos";
      Environment = pkgs.lib.mapAttrsToList (name: value: "${name}=${value}") environment;
      WorkingDirectory = config.home.homeDirectory;
      UMask = "0077";
      KillMode = "process";
      Restart = "always";
      RestartSec = 5;
    };
    Install.WantedBy = ["default.target"];
  };
}
