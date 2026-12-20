{
  config,
  pkgs,
  lib,
  inputs,
  ...
}: {
  imports = [./hardware.nix ./mcs.nix];

  home-manager.users.j = {
    imports = [
      ./home.nix
      inputs.self.outputs.homeManagerModules.default
      inputs.self.outputs.homeManagerModules.linux
      inputs.catppuccin.homeModules.catppuccin
      inputs.stylix.homeModules.stylix
      inputs.vicinae.homeManagerModules.default
      inputs.noctalia.homeModules.default
      inputs.zen-browser.homeModules.beta
    ];
  };

  # Headless server, no desktop shell services
  desktop.noctalia.enable = lib.mkForce false;
  srv.t3code.enable = true;

  # Necessary for using flakes on this system.
  nix.settings.experimental-features = ["nix-command" "flakes"];

  # Bootloader.
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  boot.kernelPackages = pkgs.linuxPackages_latest;
  networking.hostName = "6600";
  networking.networkmanager.enable = true;

  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      PermitRootLogin = "no";
    };
  };

  # Reachable as 6600.local
  services.avahi = {
    enable = true;
    openFirewall = true;
    nssmdns4 = true;
    publish = {
      enable = true;
      addresses = true;
    };
  };

  users.users.j = {
    linger = true;
    isNormalUser = true;
    extraGroups = ["networkmanager" "wheel" "video" "render"];
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILh7s/A2WOBY+O+Q10iwZ5L0dqfbVc+5IaaT9VUHvcl5 jens@Jenss-MacBook-Pro.local"
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPPIvVodq02iIsuc1TtTS/OHg60ep76xlf3WTxU26jcc j@nixos"
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKHyh2EJs5CDdPmiRIRMowuvSu8fBK/ujQ3bhzXQmY5K kevork@karch"
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIM69Jr7kV8zSYeoBg5Zvdd5YdHnSNrFe7ze9uzhUeWdv kevork@DESKTOP-AN2MVEF"
    ];
  };

  nixpkgs.config.allowUnfree = true;

  # RTX 2070 Super (TU104 / Turing) headless compute/GPU support
  hardware.graphics.enable = true;
  services.xserver.videoDrivers = ["nvidia"];
  hardware.nvidia = {
    open = true;
    modesetting.enable = true;
    nvidiaPersistenced = true;
    nvidiaSettings = false;
    package = config.boot.kernelPackages.nvidiaPackages.stable;
  };

  environment.systemPackages = with pkgs; [helix wget git pciutils];

  networking.firewall.allowedTCPPorts = [18443 25565];
  networking.firewall.allowedUDPPorts = [24454];
  users.groups.minecraft = {};
  users.users.minecraft = {
    isSystemUser = true;
    group = "minecraft";
    home = "/var/lib/minecraft";
  };
  systemd.services.minecraft-engineering = {
    description = "Engineering Minecraft server";
    wantedBy = ["multi-user.target"];
    after = ["network.target"];
    unitConfig.ConditionPathExists = "/var/lib/minecraft/engineering/world/level.dat";
    serviceConfig = {
      User = "minecraft";
      Group = "minecraft";
      StateDirectory = "minecraft";
      WorkingDirectory = "/var/lib/minecraft/engineering";
      ExecStart = "${pkgs.jdk21_headless}/bin/java -Xms4G -Xmx20G @user_jvm_args.txt @libraries/net/neoforged/neoforge/21.1.266/unix_args.txt nogui";
      Restart = "on-failure";
      RestartSec = "10s";
      TimeoutStopSec = "5min";
      UMask = "0027";
    };
  };

  systemd.services.engineering-heap-sampler = {
    description = "Read Minecraft JVM heap counters";
    wantedBy = ["multi-user.target"];
    after = ["minecraft-engineering.service"];
    path = [pkgs.coreutils pkgs.gawk pkgs.systemd pkgs.jdk21_headless];
    serviceConfig = {
      User = "minecraft";
      Group = "minecraft";
      RuntimeDirectory = "engineering-heap";
      NoNewPrivileges = true;
      Restart = "always";
      RestartSec = "10s";
    };
    script = ''
      pid=$(systemctl show minecraft-engineering.service -p MainPID --value)
      [[ "$pid" != 0 ]] || exit 0
      jstat -gc "$pid" 3000 | awk '
        NR == 1 { for (i = 1; i <= NF; i++) field[$i] = i; next }
        ("S0U" in field && "S1U" in field && "EU" in field && "OU" in field) {
          print int($(field["S0U"]) + $(field["S1U"]) + $(field["EU"]) + $(field["OU"])); fflush()
        }
      ' | while read -r kib; do
        printf '%s %s %s\n' "$pid" "$(date +%s)" "$kib" > /run/engineering-heap/sample.tmp
        mv -f /run/engineering-heap/sample.tmp /run/engineering-heap/sample
      done
    '';
  };

  system.stateVersion = "26.05";
}
