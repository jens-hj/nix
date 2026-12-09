# mcs (https://github.com/jens-hj/mcs-cli): the mod queue and nightly maintenance run for the
# Engineering Minecraft server.
#
# The program itself is a self-contained file, copied to /var/lib/mcs/bin/mcs by root. It is kept
# out of j's reach on purpose, because the nightly run executes it as root.
{pkgs, ...}: let
  settings = (pkgs.formats.toml {}).generate "mcs-config.toml" {
    default = "engineering";
    servers.engineering = {
      unit = "minecraft-engineering.service";
      instance = "/var/lib/minecraft/engineering";
      backups = "/var/backups/minecraft-engineering";
      # Full copies a good maintenance run leaves behind; older ones are deleted.
      keep_backups = 4;
      game_version = "1.21.1";
      loader = "neoforge";
      rcon_password_file = "/home/j/.local/share/engineering-monitor-web/rcon-password";
      # Seconds of chat warning before the restart.
      countdown = 300;
      # Jars that are patched or held back on purpose; these are only changed by hand.
      pinned = ["createbionics" "photon" "curios"];
      ai = {
        command = ["/home/j/.local/bin/claude" "-p" "--allowedTools" "WebFetch" "WebSearch"];
        user = "j";
        timeout = 300;
      };
    };
  };
in {
  environment.etc."mcs/config.toml".source = settings;

  systemd.tmpfiles.rules = [
    "d /var/lib/mcs 0755 root root -"
    "d /var/lib/mcs/bin 0755 root root -"
    # Queue, history and the list of installed mods. j submits mods; anyone may read.
    "d /var/lib/mcs/engineering 0755 j users -"
  ];

  systemd.services.mcs-nightly = {
    description = "Install queued Minecraft mods (does nothing when the queue is empty)";
    unitConfig.ConditionPathExists = "/var/lib/mcs/bin/mcs";
    # du, df, rsync for the backup; runuser and getent to run the AI check as j.
    path = [pkgs.coreutils pkgs.rsync pkgs.systemd pkgs.util-linux pkgs.getent "/run/current-system/sw"];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "/var/lib/mcs/bin/mcs run";
      # Countdown, stop, a full copy of the server, start: well under two hours.
      TimeoutStartSec = "2h";
    };
  };

  systemd.timers.mcs-nightly = {
    description = "Nightly Minecraft maintenance window";
    wantedBy = ["timers.target"];
    timerConfig = {
      OnCalendar = "*-*-* 05:00:00 Europe/Copenhagen";
      # A window missed while the machine was off is skipped, not run at the next boot.
      Persistent = false;
    };
  };
}
