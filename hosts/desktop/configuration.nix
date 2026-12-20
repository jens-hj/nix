# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running ‘nixos-help’).
{
  inputs,
  pkgs,
  ...
}: {
  imports = [
    # Include the results of the hardware scan.
    ./hardware.nix
    # Privileged wrapper for vicinae's input server (paste to window, snippets)
    inputs.vicinae.nixosModules.default
  ];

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

  nixpkgs.overlays = [
    inputs.nur.overlays.default
    (final: prev: let
      # Slow unfree builds come from a hand-bumped nixpkgs (see flake.nix).
      pinned = import inputs.nixpkgs-pinned {
        inherit (prev.stdenv.hostPlatform) system;
        config.allowUnfree = true;
      };
      # 0.21.6 treats its own reads as changes and continuously rewrites
      # store_blobs on Linux. Use the upstream fix (modrinth/code#7984)
      # until the pinned Nixpkgs includes it. Keep the NixOS game wrapper.
      modrinth =
        if prev.lib.versionAtLeast pinned.modrinth-app.version "0.21.10"
        then pinned.modrinth-app
        else
          pinned.modrinth-app.override {
            modrinth-app-unwrapped = pinned.callPackage ./modrinth-linux.nix {};
          };
    in {
      inherit (pinned) bambu-studio;

      # OneDriver 0.15 rewrites every cached inode after each poll, even
      # when idle. Keep saving local edits, but skip identical records.
      onedriver = prev.onedriver.overrideAttrs (old: {
        patches = (old.patches or []) ++ [./onedriver-metadata.patch];
      });

      # wrapFirefox touches "$out/lib/firefoxpwa/is-packaged-app", but the
      # unwrapped package only ships lib/mozilla, so the dir is missing and the
      # build fails. Create it in the wrapper, so the unwrapped package still
      # comes from the binary cache.
      firefoxpwa = prev.firefoxpwa.overrideAttrs (old: {
        buildCommand = ''
          mkdir -p $out/lib/firefoxpwa
          ${old.buildCommand}
        '';
      });

      # Nixpkgs invokes wrapGAppsHook manually from postBuild without the
      # output name that newer versions of the hook require.
      modrinth-app = modrinth.overrideAttrs (old: {
        # Minecraft 26.3 uses SDL3. Its libOpenGL loader fails under XWayland;
        # provide the native Wayland libraries and the Vulkan fallback loader.
        runtimeDependencies =
          old.runtimeDependencies
          + ":"
          + prev.lib.makeLibraryPath [
            pinned.wayland
            pinned.libxkbcommon
            pinned.vulkan-loader
          ];
        buildCommand = ''
          output=out
          gappsWrapperArgs+=(--set-default SDL_VIDEO_DRIVER wayland)
          ${old.buildCommand}
        '';
      });

      #     modrinth-app-unwrapped = prev.modrinth-app-unwrapped.overrideAttrs (old: {
      #       postPatch = ''
      #         ${old.postPatch or ""}
      #         sed -i '1i #![allow(dead_code)]' packages/app-lib/src/event/mod.rs
      #       '';
      #     });

      #     modrinth-app = prev.modrinth-app.overrideAttrs (old: {
      #       nativeBuildInputs = (old.nativeBuildInputs or []) ++ [pkgs.wrapGAppsHook3];
      #       buildInputs = (old.buildInputs or []) ++ [pkgs.gsettings-desktop-schemas];

      #       preFixup = ''
      #         ${old.preFixup or ""}
      #         gappsWrapperArgs+=(
      #           --set GDK_BACKEND x11
      #           --prefix XDG_DATA_DIRS : "${pkgs.gsettings-desktop-schemas}/share:${pkgs.gtk3}/share"
      #         )
      #       '';
      #     });

      #     # Replace turbo with a functional stub that runs builds via pnpm
      #     turbo-unwrapped = final.writeShellScriptBin "turbo" ''
      #       # Stub turbo that delegates to pnpm for actual building
      #       echo "Using turbo stub - delegating to pnpm"

      #       # Parse arguments to extract the actual command and filter
      #       COMMAND=""
      #       FILTER=""
      #       while [[ $# -gt 0 ]]; do
      #         case $1 in
      #           run)
      #             shift
      #             COMMAND="$1"
      #             shift
      #             ;;
      #           --filter=*)
      #             FILTER="''${1#*=}"
      #             shift
      #             ;;
      #           --filter)
      #             shift
      #             FILTER="$1"
      #             shift
      #             ;;
      #           *)
      #             shift
      #             ;;
      #         esac
      #       done

      #       # If we have a filter, run the command in that package
      #       if [ -n "$FILTER" ] && [ -n "$COMMAND" ]; then
      #         echo "Running: pnpm --filter=$FILTER run $COMMAND"
      #         exec ${final.pnpm}/bin/pnpm --filter="$FILTER" run "$COMMAND"
      #       elif [ -n "$COMMAND" ]; then
      #         echo "Running: pnpm run $COMMAND"
      #         exec ${final.pnpm}/bin/pnpm run "$COMMAND"
      #       else
      #         echo "Turbo stub: no command to run"
      #         exit 0
      #       fi
      #     '';

      #     turbo = final.turbo-unwrapped;
    })
  ];

  srv.minecraft.enable = false;

  desktop.luciole.enable = true;

  services.pcscd.enable = true;
  services.udev.extraRules = ''
    # Rules for Oryx web flashing and live training
    KERNEL=="hidraw*", ATTRS{idVendor}=="16c0", MODE="0664", GROUP="plugdev"
    KERNEL=="hidraw*", ATTRS{idVendor}=="3297", MODE="0664", GROUP="plugdev"

    # Legacy rules for live training over webusb (Not needed for firmware v21+)
    # Rule for all ZSA keyboards
    SUBSYSTEM=="usb", ATTR{idVendor}=="3297", GROUP="plugdev"
    # Rule for the Moonlander
    SUBSYSTEM=="usb", ATTR{idVendor}=="3297", ATTR{idProduct}=="1969", GROUP="plugdev"
    # Rule for the Ergodox EZ
    SUBSYSTEM=="usb", ATTR{idVendor}=="feed", ATTR{idProduct}=="1307", GROUP="plugdev"
    # Rule for the Planck EZ
    SUBSYSTEM=="usb", ATTR{idVendor}=="feed", ATTR{idProduct}=="6060", GROUP="plugdev"

    # Wally Flashing rules for the Ergodox EZ
    ATTRS{idVendor}=="16c0", ATTRS{idProduct}=="04[789B]?", ENV{ID_MM_DEVICE_IGNORE}="1"
    ATTRS{idVendor}=="16c0", ATTRS{idProduct}=="04[789A]?", ENV{MTP_NO_PROBE}="1"
    SUBSYSTEMS=="usb", ATTRS{idVendor}=="16c0", ATTRS{idProduct}=="04[789ABCD]?", MODE:="0666"
    KERNEL=="ttyACM*", ATTRS{idVendor}=="16c0", ATTRS{idProduct}=="04[789B]?", MODE:="0666"

    # Keymapp / Wally Flashing rules for the Moonlander and Planck EZ
    SUBSYSTEMS=="usb", ATTRS{idVendor}=="0483", ATTRS{idProduct}=="df11", MODE:="0666", SYMLINK+="stm32_dfu"
    # Keymapp Flashing rules for the Voyager
    SUBSYSTEMS=="usb", ATTRS{idVendor}=="3297", MODE:="0666", SYMLINK+="ignition_dfu"

    # Voyager "System Control" interface is misdetected as a joystick (breaks SDL/Controlify)
    SUBSYSTEM=="input", ATTRS{idVendor}=="3297", ATTRS{idProduct}=="1977", ENV{ID_INPUT_JOYSTICK}=="?*", ENV{ID_INPUT_JOYSTICK}=""
  '';

  nix = {
    gc = {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 7d";
    };
    optimise.automatic = true;
    settings.experimental-features = [
      "nix-command"
      "flakes"
    ];
  };

  virtualisation = {
    containers.enable = true;
    podman = {
      enable = true;
      dockerCompat = true;
      defaultNetwork.settings.dns_enabled = true;
    };
    libvirtd.enable = true;
    spiceUSBRedirection.enable = true;
    waydroid.enable = true;
  };

  hardware = {
    bluetooth = {
      enable = true;
      powerOnBoot = true;
      input = {
        General.UserspaceHID = true;
      };
      settings = {
        General = {
          Experimental = true;
          FastConnectable = true;
        };
        Policy.AutoEnable = true;
      };
    };
    i2c.enable = true;
    graphics = {
      enable = true;
      enable32Bit = true;

      extraPackages = with pkgs; [
        mesa
        libva
        libvdpau-va-gl
        libva-vdpau-driver
        # TBoI compat attempt
        libva
        libGL
        SDL2
        libglvnd
      ];

      extraPackages32 = with pkgs.pkgsi686Linux; [
        mesa
        libva
        libvdpau-va-gl
        libva-vdpau-driver
        # TBoI compat attempt
        libva
        libGL
        SDL2
        libglvnd
      ];
    };
  };

  fileSystems."/mnt/kingston" = {
    device = "/dev/disk/by-uuid/bfcb9cad-1ff2-4a15-b378-609ebff4e096";
    fsType = "ext4";
    options = ["nofail" "x-systemd.device-timeout=5s" "nosuid" "nodev"];
  };

  boot = {
    supportedFilesystems = ["ntfs"];
    loader = {
      systemd-boot.enable = true;
      efi.canTouchEfiVariables = true;
    };
    kernelPackages = pkgs.linuxPackages_latest;
    kernelModules = ["hid-magicmouse" "hid-playstation" "v4l2loopback"];
    # v4l2loopback: virtual webcam device used by OBS Virtual Camera
    extraModulePackages = [pkgs.linuxPackages_latest.v4l2loopback];
    extraModprobeConfig = ''
      options v4l2loopback devices=1 video_nr=1 card_label="OBS Cam" exclusive_caps=1
    '';
    kernelParams = ["acpi_backlight=vendor"];
    binfmt = {
      emulatedSystems = [
        "aarch64-linux"
        "armv7l-linux"
      ];
      # Use Nixpkgs static emulators so ARM binaries also work in containers.
      preferStaticEmulators = true;
    };
  };

  networking.hostName = "j-nixos-d";
  networking.networkmanager.enable = true;
  # Chromecast from the browser: mDNS discovery and the mirroring stream
  networking.firewall.interfaces.enp8s0 = {
    allowedUDPPorts = [5353];
    allowedUDPPortRanges = [
      {
        from = 32768;
        to = 61000;
      }
    ];
  };
  time.timeZone = "Europe/Copenhagen";

  i18n.defaultLocale = "en_DK.UTF-8";
  i18n.extraLocaleSettings = {
    LC_ADDRESS = "da_DK.UTF-8";
    LC_IDENTIFICATION = "da_DK.UTF-8";
    LC_MEASUREMENT = "da_DK.UTF-8";
    LC_MONETARY = "da_DK.UTF-8";
    LC_NAME = "da_DK.UTF-8";
    LC_NUMERIC = "da_DK.UTF-8";
    LC_PAPER = "da_DK.UTF-8";
    LC_TELEPHONE = "da_DK.UTF-8";
    LC_TIME = "da_DK.UTF-8";
  };

  services = {
    tailscale.enable = true;
    xserver.xkb = {
      layout = "us";
      variant = "";
    };

    gnome.gnome-keyring.enable = true;

    displayManager.ly = {
      enable = true;
    };

    # ly + cage: ly runs inside a single-output cage Wayland kiosk on DP-2.
    # Custom display-manager.service replaces the stock services.displayManager.ly module
    # so we control the launch chain (cage → foot → ly) and constrain output via WLR_OUTPUTS.

    printing.enable = true;

    # Enable sound with pipewire.
    pulseaudio.enable = false;
    pipewire = {
      enable = true;
      alsa.enable = true;
      alsa.support32Bit = true;
      pulse.enable = true;
    };
    flatpak.enable = true;
  };

  systemd.user.services.orca.enable = false;

  security = {
    rtkit.enable = true;
    pam.services.login.enableGnomeKeyring = true;
    pam.services.ly = {
      startSession = true;
      unixAuth = true;
      enableGnomeKeyring = true;
    };
  };

  users.defaultUserShell = pkgs.fish;
  users.groups.plugdev = {};
  users.users.j = {
    isNormalUser = true;
    description = "j";
    extraGroups = [
      "networkmanager"
      "wheel"
      "docker"
      "plugdev"
      "libvirtd"
      "kvm"
      "video"
      "render"
      "i2c"
    ];
  };

  # Install firefox.
  programs = {
    obs-studio = {
      enable = true;
      # iPhone camera via OBS Media Source (RTSP/MJPEG) — no plugin needed
      # Install any free "IP camera" app on iPhone, paste the stream URL into
      # OBS → Add Source → Media Source, then Start Virtual Camera → /dev/video1
    };
    virt-manager.enable = true;
    appimage = {
      enable = true;
      # binfmt_misc registration: kernel detects AppImage magic bytes and runs
      # them through appimage-run, so ./foo.AppImage just works
      binfmt = true;
    };
    niri.enable = true;
    steam = {
      enable = true;
      remotePlay.openFirewall = true; # Open ports in the firewall for Steam Remote Play
      dedicatedServer.openFirewall = true; # Open ports in the firewall for Source Dedicated Server
      localNetworkGameTransfers.openFirewall = true; # Open ports in the firewall for Steam Local Network Game Transfers

      gamescopeSession.enable = true;

      # And this for better compatibility:
      extraCompatPackages = with pkgs; [
        proton-ge-bin
        libXcursor
        libXi
        libXinerama
        libXScrnSaver
        libpng
        libpulseaudio
        libvorbis
        stdenv.cc.cc.lib
        libkrb5
        keyutils
      ];
    };
    # something else?
  };

  # Allow unfree packages
  nixpkgs.config = {
    allowUnfree = true;
    permittedInsecurePackages = [
      "libsoup-2.74.3"
      "openclaw-2026.3.12"
      "electron-39.8.10"
      "pnpm-10.29.2"
    ];
  };

  # List packages installed in system profile. To search, run:
  # $ nix search wget
  environment.systemPackages = with pkgs; [
    helix
    wget
    pciutils
    xwayland
    xwayland-satellite
    qemu
    gsettings-desktop-schemas
    gtk3
    ffmpeg # Not strictly required, but ensures VAAPI stack is complete
    libva-utils # For testing with 'vainfo' command
    firefoxpwa
    # For Windows VM
    swtpm
    OVMF
  ];

  environment.variables = {
    DISTROBOX_HOST_PATH = "/home/j/.local/bin";
    LIBVA_DRIVER_NAME = "radeonsi";
    LIBVA_DRIVERS_PATH = "/run/opengl-driver/lib/dri";
    VDPAU_DRIVER_PATH = "/run/opengl-driver/lib/vdpau";
    MOZ_DISABLE_RDD_SANDBOX = "1";
    # Enable native Wayland mode for all Chromium/Electron apps (Brave, Vesktop, etc.)
    # Without this they fall back to XWayland and lose GPU acceleration + PipeWire screen capture
    NIXOS_OZONE_WL = "1";
    ELECTRON_OZONE_PLATFORM_HINT = "auto";
    # Hint Electron apps to use PipeWire for screen capture
    ELECTRON_ENABLE_PIPEWIRE = "1";
    # Force Vulkan to prefer the discrete AMD GPU over the Intel iGPU
    # Fixes WebGPU adapter selection and ensures Vulkan apps use the RX 9070 XT
    MESA_VK_DEVICE_SELECT = "1002:7550";
  };

  environment.pathsToLink = [
    "/share/gsettings-schemas"
  ];

  # environment.etc = {
  #   "ly/blackhole.dur".source = ./assets/blackhole-smooth-240x67.dur;
  #   "ly/config.ini".source = lyConfigIni;
  # };

  # systemd.services.display-manager = {
  #   description = "Cage + Ly login screen (single-output Wayland kiosk)";
  #   after = [
  #     "systemd-user-sessions.service"
  #     "plymouth-quit.service"
  #     "getty@tty1.service"
  #   ];
  #   conflicts = ["getty@tty1.service"];
  #   wantedBy = ["graphical.target"];
  #   serviceConfig = {
  #     Type = "simple";
  #     ExecStart = cageLyRunner;
  #     Restart = "always";
  #     RestartSec = 1;
  #     User = "root";
  #     StandardInput = "tty";
  #     StandardOutput = "journal";
  #     StandardError = "journal";
  #     TTYPath = "/dev/tty1";
  #     TTYReset = true;
  #     TTYVHangup = true;
  #     TTYVTDisallocate = true;
  #   };
  # };

  # Vicinae
  nix.settings = {
    # Keep local builds usable alongside desktop applications. These settings
    # control separate derivations and compiler workers within each derivation.
    max-jobs = 1;
    cores = 4;
    extra-substituters = ["https://vicinae.cachix.org"];
    extra-trusted-public-keys = ["vicinae.cachix.org-1:1kDrfienkGHPYbkpNj1mWTr7Fm1+zcenzgTizIcI3oc="];
  };

  # Builds run under the daemon, so changing only nr's process priority would
  # not constrain compilers. Enforce a shared budget for the daemon and builds.
  systemd.services.nix-daemon.serviceConfig = {
    CPUQuota = "800%"; # At most half of this desktop's 16 logical CPUs.
    CPUWeight = 20;
    IOWeight = 20;
    Nice = 10;
    MemoryHigh = "16G";
    MemoryMax = "20G";
    MemorySwapMax = "2G";
  };

  system.stateVersion = "25.05";
}
