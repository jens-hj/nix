{config, pkgs, ...}: let
  # The filtered Relay snapshot and its flake.lock live only on GMK.
  relay = builtins.getFlake "path:/home/gmk/.local/share/relay/source?narHash=sha256-77bUFnlZ00s1aUORzJcVz77Yvi8FzGUGYRgUfqoMUHM=";
in {
  imports = [relay.homeManagerModules.default];

  services.relay = {
    enable = true;
    webPackage = relay.packages.${pkgs.stdenv.hostPlatform.system}.relay-web;
    tokenFile = "${config.xdg.configHome}/relay/admin-token";
    setupTokenFile = "${config.xdg.configHome}/relay/setup-token";
    databasePath = "${config.xdg.dataHome}/relay/workspace.sqlite3";
    # Public door is the Pi cluster's Traefik ingress (gitops repo, relay/relay.yml),
    # which terminates TLS and forwards to this host's LAN address. Relay accepts
    # browser writes from this exact Origin only, so the old Funnel URL is retired.
    publicOrigin = "https://relay.unincorporated.dev";
    # Reachable from the cluster nodes; port 7331 is opened in configuration.nix.
    listenAddress = "0.0.0.0";
    port = 7331;
  };
}
