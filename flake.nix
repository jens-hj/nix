{
  description = "Nixos config flake";

  nixConfig = {
    extra-substituters = ["https://nixos-raspberrypi.cachix.org"];
    extra-trusted-public-keys = [
      "nixos-raspberrypi.cachix.org-1:4iMO9LXa8BqhU+Rpg6LQKiGa2lsNh/j2oiYLNOQ5sPI="
    ];
  };

  inputs = {
    # Nix packages and Home Manager
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    # Fixed revision for slow packages without a binary cache (unfree:
    # bambu-studio, modrinth-app), so `nix flake update` does not recompile
    # them. Bump the rev by hand to update those apps.
    nixpkgs-pinned.url = "github:nixos/nixpkgs/e713fda5ec9fad59317d86214b1ee646a11896ea";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Nix darwin for MacOS
    nix-darwin = {
      url = "github:lnl7/nix-darwin";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Nix WSL for WSL
    nixos-wsl = {
      url = "github:nix-community/NixOS-WSL";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Theming
    catppuccin.url = "github:catppuccin/nix";
    stylix = {
      url = "github:danth/stylix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-colors.url = "github:misterio77/nix-colors";
    # awww.url = "git+https://codeberg.org/LGFae/awww";

    # Desktop Environment
    vicinae.url = "github:vicinaehq/vicinae"; # tell Nixos where to get Vicinae
    niri.url = "github:sodiboo/niri-flake";
    # NOTE: no `inputs.nixpkgs.follows`, so the patched shell is recompiled
    # only when noctalia itself updates, not on every nixpkgs bump.
    noctalia.url = "github:noctalia-dev/noctalia-shell";

    # File manager from the Noctalia project.
    # NOTE: the `cachix` branch tracks the latest CI-cached commit; do NOT add
    # `inputs.nixpkgs.follows`, it would invalidate the binary cache.
    luciole.url = "github:noctalia-dev/luciole/cachix";

    # Terminal
    termy = {
      url = "github:lassejlv/termy";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Fish plugins
    git-fish = {
      url = "github:kpbaks/git.fish";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Gaming
    nix-minecraft.url = "github:Infinidoge/nix-minecraft";

    # CAD
    # NOTE: no `inputs.nixpkgs.follows`, so the Rust build is redone only when
    # solidcraft itself updates, not on every nixpkgs bump.
    solidcraft.url = "github:tangency-labs/solidcraft";

    git.url = "github:kpbaks/git.fish";
    ctrl-z.url = "github:kpbaks/ctrl-z.fish";
    autols.url = "github:kpbaks/autols.fish";
    border.url = "github:kpbaks/border.fish";
    what-changed.url = "github:kpbaks/what-changed.fish";

    # Browsers
    zen-browser = {
      url = "github:0xc000022070/zen-browser-flake";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        home-manager.follows = "home-manager";
      };
    };

    # Firefox/browser extensions
    nur = {
      url = "github:nix-community/NUR";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # T3 Code
    # NOTE: must follow our nixpkgs: with its own (older glibc) the system
    # mesa driver fails to load and Electron falls back to CPU rendering.
    t3code = {
      url = "github:omarcresp/t3code-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Raspberry Pi 5 support (firmware, kernel, bootloader).
    # NOTE: do NOT override `inputs.nixpkgs.follows` here — the upstream cachix
    # only has artifacts built against their pinned nixpkgs. Following our
    # nixpkgs invalidates the kernel/firmware cache and forces source rebuilds.
    nixos-raspberrypi.url = "github:nvmd/nixos-raspberrypi/main";
  };

  outputs = {
    self,
    nix-darwin,
    nixpkgs,
    home-manager,
    ...
  } @ inputs: {
    homeManagerModules.default = ./modules/home;
    homeManagerModules.linux = ./modules/home-linux;
    nixosModules.default = ./modules/nixos;
    darwinModules.default = ./modules/darwin;

    nixosConfigurations.default = nixpkgs.lib.nixosSystem {
      # inherit pkgs;
      specialArgs = {inherit inputs;};
      modules = [
        ./hosts/default/configuration.nix
        home-manager.nixosModules.default
        self.nixosModules.default
        inputs.catppuccin.nixosModules.catppuccin
      ];
    };
    nixosConfigurations."gmk" = nixpkgs.lib.nixosSystem {
      # inherit pkgs;
      specialArgs = {inherit inputs;};
      modules = [
        ./hosts/gmk/configuration.nix
        home-manager.nixosModules.default
        self.nixosModules.default
        inputs.catppuccin.nixosModules.catppuccin
      ];
    };
    nixosConfigurations."6600" = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      specialArgs = {inherit inputs;};
      modules = [
        ./hosts/6600/configuration.nix
        home-manager.nixosModules.default
        self.nixosModules.default
        inputs.catppuccin.nixosModules.catppuccin
        inputs.stylix.nixosModules.stylix
      ];
    };
    nixosConfigurations."rp4j" = nixpkgs.lib.nixosSystem {
      specialArgs = {inherit inputs;};
      modules = [
        ./hosts/rp4j/configuration.nix
        home-manager.nixosModules.default
        self.nixosModules.default
        inputs.catppuccin.nixosModules.catppuccin
        inputs.stylix.nixosModules.stylix
      ];
    };
    nixosConfigurations."rp5j" = inputs.nixos-raspberrypi.lib.nixosSystem {
      specialArgs = {inherit inputs;};
      modules = [
        ({...}: {
          imports = with inputs.nixos-raspberrypi.nixosModules; [
            raspberry-pi-5.base
            raspberry-pi-5.page-size-16k
          ];
        })
        ./hosts/rp5j/configuration.nix
        home-manager.nixosModules.default
        self.nixosModules.default
        # Catppuccin's nixos module references options (e.g.
        # `services.displayManager.generic`) that don't exist on the older
        # nixpkgs pinned by nixos-raspberrypi, so stub `catppuccin` here
        # instead. `visuals.theme.enable = false` on this host means none of
        # the catppuccin assignments actually fire.
        ({lib, ...}: {
          options.catppuccin = {
            enable = lib.mkOption {
              type = lib.types.bool;
              default = false;
            };
            flavor = lib.mkOption {
              type = lib.types.str;
              default = "mocha";
            };
            autoEnable = lib.mkOption {
              type = lib.types.bool;
              default = false;
            };
          };
        })
      ];
    };
    nixosConfigurations."desktop" = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      specialArgs = {
        inherit inputs;
      };
      modules = [
        ./hosts/desktop/configuration.nix
        home-manager.nixosModules.default
        self.nixosModules.default
        inputs.catppuccin.nixosModules.catppuccin
        inputs.stylix.nixosModules.stylix
      ];
    };
    nixosConfigurations."wsl" = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      specialArgs = {inherit inputs;};
      modules = [
        ./hosts/wsl/configuration.nix
        home-manager.nixosModules.default
        inputs.nixos-wsl.nixosModules.wsl
      ];
    };
    nixosConfigurations."systematic" = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      specialArgs = {inherit inputs;};
      modules = [
        ./hosts/systematic/configuration.nix
        home-manager.nixosModules.default
        self.nixosModules.default
        inputs.nixos-wsl.nixosModules.wsl
        inputs.catppuccin.nixosModules.catppuccin
        inputs.stylix.nixosModules.stylix
      ];
    };
    # Install `nix-darwin` from https://github.com/nix-darwin/nix-darwin?tab=readme-ov-file#readme
    # Build darwin flake using:
    # $ darwin-rebuild switch --flake ./<path>/<to>/<this>/<repo>/#macbook
    # Or for the first time to get nix-darwin initially:
    # $ sudo nix run github:lnl7/nix-darwin/master -- switch --flake ./<path>/<to>/<this>/<repo>/#macbook
    darwinConfigurations."macbook" = nix-darwin.lib.darwinSystem {
      # inherit pkgs;
      system = "aarch64-darwin";
      specialArgs = {inherit inputs;};
      modules = [
        ./hosts/macbook/configuration.nix
        home-manager.darwinModules.home-manager
        self.darwinModules.default
      ];
    };
  };
}
