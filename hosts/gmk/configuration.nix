{
  pkgs,
  inputs,
  lib,
  ...
}: let
  rateCalculator = pkgs.requireFile {
    name = "RateCalculator_3.4.1.zip";
    sha1 = "82626507cb37300eca956e932a41db23ff6b213c";
    url = "https://mods.factorio.com/mod/RateCalculator/downloads";
  };
  flib = pkgs.requireFile {
    name = "flib_0.17.2.zip";
    sha1 = "6c7cedeefbdce89348d1e979a24e5706fd5a4311";
    url = "https://mods.factorio.com/mod/flib/downloads";
  };
  extraZoom = pkgs.requireFile {
    name = "ExtraZoom_3.1.0.zip";
    # Release checksum from https://mods.factorio.com/api/mods/ExtraZoom
    sha1 = "30040042038b242b19a382fafd6b41db4a0d4464";
    url = "https://mods.factorio.com/mod/ExtraZoom/downloads";
    meta.license = lib.licenses.unlicense;
  };
  textPlates = pkgs.requireFile {
    name = "textplates_0.8.0.zip";
    # Release checksum from https://mods.factorio.com/api/mods/textplates
    sha1 = "52ad7236dcff98f427e93c85de8b52f2ea13f21b";
    url = "https://mods.factorio.com/mod/textplates/downloads";
    meta.license = lib.licenses.lgpl3Only;
  };
  lawnMower = pkgs.requireFile {
    name = "lawn-mower_0.2.2.zip";
    # Release checksum from https://mods.factorio.com/api/mods/lawn-mower
    sha1 = "2d5bd00155dc0881b99a91bdc4c98c274771e6e1";
    url = "https://mods.factorio.com/mod/lawn-mower/downloads";
  };
  cleanedConcrete = pkgs.requireFile {
    name = "CleanedConcrete_2.1.0.zip";
    # Release checksum from https://mods.factorio.com/api/mods/CleanedConcrete
    sha1 = "540b9737b490a0534f6fcfe55a4591d60c5e55f6";
    url = "https://mods.factorio.com/mod/CleanedConcrete/downloads";
    meta.license = lib.licenses.mit;
  };
in {
  imports = [./hardware.nix];

  srv = {
    t3code = {
      enable = true;
      user = "gmk";
    };
    minecraft = {
      enable = false;
      # importExistingFiles = "/home/gmk/srv/minecraft/commune-bak";
    };
    nas.enable = lib.mkForce true;
    zigbee.enable = lib.mkForce true;
  };

  home-manager.users.gmk = {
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

  # Necessary for using flakes on this system.
  nix.settings.experimental-features = ["nix-command" "flakes"];

  # Bootloader.
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  boot.kernelPackages = pkgs.linuxPackages_latest;
  networking.hostName = "gmk1";
  networking.networkmanager.enable = true;
  # Relay (hosts/gmk/relay.nix): plain HTTP from the Pi cluster's Traefik, which
  # serves it as https://relay.unincorporated.dev.
  # Only the cluster nodes may reach it: Traefik's traffic leaves a node with that
  # node's address, and it can run on any of them. List every node here
  # (`kubectl get nodes -o wide`) — a missing one shows up as intermittent 502s.
  networking.firewall.extraCommands = lib.concatMapStrings (node: ''
    iptables -A nixos-fw -p tcp -s ${node} --dport 7331 -j nixos-fw-accept
  '') [
    "192.168.0.125" # k3s server
  ];

  time.timeZone = "Europe/Copenhagen";

  security.rtkit.enable = true;

  services.openssh = {
    enable = true;
    settings.PasswordAuthentication = true;
  };

  services.factorio = {
    enable = true;
    openFirewall = true;
    # Pin the server release while nixpkgs' experimental package lags behind.
    package = pkgs.factorio-headless-experimental.overrideAttrs (_: rec {
      version = "2.1.25";
      src = pkgs.fetchurl {
        name = "factorio_headless_x64-${version}.tar.xz";
        url = "https://factorio.com/get-download/${version}/headless/linux64";
        # https://factorio.com/download/sha256sums/
        sha256 = "78da2f5aa99e9e0af7586d6bf82c04aae91165d53036720dabb26e855688f3ae";
      };
    });
    saveName = "pjkk2";
    allowedPlayers = ["Avianastra" "KevorkC" "kpbs5" "personpal"];
    description = "pjkk2";
    game-name = "pjkk2";
  };

  # Install mods from the Nix store; the service cannot access home directories.
  # Space Age expansion mods are enabled for the pjkk2 save.
  systemd.services.factorio.preStart = lib.mkBefore ''
    mkdir -p /var/lib/factorio/mods
    install -m 0644 ${rateCalculator} /var/lib/factorio/mods/RateCalculator_3.4.1.zip
    install -m 0644 ${flib} /var/lib/factorio/mods/flib_0.17.2.zip
    install -m 0644 ${cleanedConcrete} /var/lib/factorio/mods/CleanedConcrete_2.1.0.zip
    install -m 0644 ${lawnMower} /var/lib/factorio/mods/lawn-mower_0.2.2.zip
    install -m 0644 ${extraZoom} /var/lib/factorio/mods/ExtraZoom_3.1.0.zip
    install -m 0644 ${textPlates} /var/lib/factorio/mods/textplates_0.8.0.zip
    install -m 0644 ${pkgs.writeText "factorio-mod-list.json" (builtins.toJSON {
      mods = [
        {
          name = "RateCalculator";
          enabled = true;
        }
        {
          name = "flib";
          enabled = true;
        }
        {
          name = "base";
          enabled = true;
        }
        {
          name = "CleanedConcrete";
          enabled = true;
        }
        {
          name = "lawn-mower";
          enabled = true;
        }
        {
          name = "ExtraZoom";
          enabled = true;
        }
        {
          name = "textplates";
          enabled = true;
        }
        {
          name = "space-age";
          enabled = true;
        }
        {
          name = "quality";
          enabled = true;
        }
        {
          name = "elevated-rails";
          enabled = true;
        }
        {
          name = "recycler";
          enabled = true;
        }
      ];
    })} /var/lib/factorio/mods/mod-list.json
  '';

  users.defaultUserShell = pkgs.fish;
  users.users.gmk = {
    isNormalUser = true;
    linger = true;
    extraGroups = ["networkmanager" "wheel"];
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILh7s/A2WOBY+O+Q10iwZ5L0dqfbVc+5IaaT9VUHvcl5 jens@Jenss-MacBook-Pro.local"
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPPIvVodq02iIsuc1TtTS/OHg60ep76xlf3WTxU26jcc j@nixos"
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKHyh2EJs5CDdPmiRIRMowuvSu8fBK/ujQ3bhzXQmY5K kevork@karch"
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIM69Jr7kV8zSYeoBg5Zvdd5YdHnSNrFe7ze9uzhUeWdv kevork@DESKTOP-AN2MVEF"
    ];
  };

  # # NAS setup
  # users.groups.nas = {};

  # users.users.kevork = {
  #   isSystemUser = true;
  #   group = "nas";
  # };

  # users.users.jens = {
  #   isSystemUser = true;
  #   group = "nas";
  # };

  # systemd.tmpfiles.rules = [
  #   "d /srv/nas/kevork 0700 kevork nas -"
  #   "d /srv/nas/jens 0700 jens nas -"
  #   "d /srv/nas/shared 0770 root nas -"
  # ];

  # services.samba = {
  #   enable = true;
  #   openFirewall = true;
  #   winbindd.enable = false;
  #   settings = {
  #     global = {
  #       "server string" = "NAS";
  #       "security" = "user";
  #       "server min protocol" = "SMB2";
  #     };
  #     kevork = {
  #       path = "/srv/nas/kevork";
  #       browseable = "yes";
  #       "read only" = "no";
  #       "valid users" = "kevork";
  #     };
  #     jens = {
  #       path = "/srv/nas/jens";
  #       browseable = "yes";
  #       "read only" = "no";
  #       "valid users" = "jens";
  #     };
  #     shared = {
  #       path = "/srv/nas/shared";
  #       browseable = "yes";
  #       "read only" = "no";
  #       "valid users" = "@nas";
  #       "force group" = "nas";
  #       "create mask" = "0660";
  #       "directory mask" = "0770";
  #     };
  #   };
  # };

  # # NAS macOS discovery (mDNS/Bonjour)
  # services.avahi = {
  #   enable = true;
  #   openFirewall = true;
  #   publish.enable = true;
  #   publish.userServices = true;
  #   extraServiceFiles = {
  #     smb = ''
  #       <?xml version="1.0" standalone='no'?>
  #       <!DOCTYPE service-group SYSTEM "avahi-service.dtd">
  #       <service-group>
  #         <name replace-wildcards="yes">%h</name>
  #         <service>
  #           <type>_smb._tcp</type>
  #           <port>445</port>
  #         </service>
  #       </service-group>
  #     '';
  #   };
  # };

  # # NAS Windows 11 discovery (WS-Discovery)
  # services.samba-wsdd = {
  #   enable = true;
  #   openFirewall = true;
  # };

  # # Zigbee
  # services.mosquitto = {
  #   enable = true;
  #   listeners = [
  #     {
  #       acl = ["pattern readwrite #"];
  #       omitPasswordAuth = true;
  #       settings.allow_anonymous = true;
  #     }
  #   ];
  # };

  # services.zigbee2mqtt = {
  #   enable = true;
  #   settings = {
  #     permit_join = true;
  #     mqtt = {
  #       server = "mqtt://localhost:1883";
  #     };
  #     serial = {
  #       port = "/dev/serial/by-id/usb-Itead_Sonoff_Zigbee_3.0_USB_Dongle_Plus_V2_1ce401eb8212ef11b26c6db8bf9df066-if00-port0";
  #       adapter = "ember";
  #     };
  #     frontend = {
  #       port = 8081;
  #     };
  #     advanced = {
  #       log_level = "info";
  #     };
  #   };
  # };

  # networking.firewall.allowedTCPPorts = [8081];
  # # End of Zigbee config

  nixpkgs.config.allowUnfree = true;

  environment = {systemPackages = with pkgs; [helix wget git];};

  system.stateVersion = "25.05";
}
