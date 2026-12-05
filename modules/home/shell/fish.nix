{
  pkgs,
  config,
  lib,
  inputs,
  ...
}: {
  options = {
    shell.fish.enable = lib.mkEnableOption "enable custom configured fish";
    shell.brew.enable = lib.mkEnableOption "enable homebrew in fish";
    shell.fish.zellij.autoStart = lib.mkEnableOption "enable zellij autostart";
  };

  config = lib.mkIf config.shell.fish.enable {
    home.packages = with pkgs; [ grc eza tree sqlite pre-commit ];

    programs = {
      fish = {
        enable = true;
        shellAbbrs = {
          wgradle = "pwsh.exe -c ./gradlew";
          wgradleb = "pwsh.exe -c ./gradlew build";
          wgradlebd = "pwsh.exe -c ./gradlew build deploy";
          wgradled = "pwsh.exe -c ./gradlew deploy";
          wind = {
            position = "anywhere";
            setCursor = true;
            expansion = "/mnt/c/Users/jjs/%";
          };
          PS = "pwsh.exe";
          rf = "exec fish";
          rfc = "clear && exec fish";
          obs = "pushd ~/repos/notes; git status; git add .; gstatus; git commit --message 'commit from abbr'; gstatus; git push; popd;";
          xc-sim = "xcodebuild -scheme Nanolet -destination 'platform=iOS Simulator,name=iPhone 16' BUILD_DIR=./build; xcrun simctl install booted ./build/Debug-iphonesimulator/Nanolet.app/; xcrun simctl launch booted Unincorporated.Dev.Nanolet";
          lg = "lazygit";
          e = "exit";
          mcwho = "nix shell nixpkgs#python3Packages.mcstatus -c mcstatus 192.168.0.127 status";
        };
        shellAliases = {
          space = "duf --hide-fs squashfs";
          ls = "eza --icons --group-directories-first --classify --grid";
          ll = "eza --icons --group-directories-first --classify --long --header --git";
          ns = "nix-search-tv print | fzf --preview 'nix-search-tv preview {}' --scheme history";
        };
        interactiveShellInit = ''
          set fish_greeting # Disable greeting

          # Theming authority depends on the emulator.
          #
          # Termy ships its own complete palette (the shell-decide theme
          # resolves to themes::termy(), background #0b1020), so use ANSI
          # palette names only and let termy resolve them. Switching theme in
          # termy then re-colours fish live, with no reload. Hard-coded hex
          # here is what clashed before: catppuccin surfaces like 313244 do
          # not exist in termy's palette, so fish-painted cell backgrounds
          # disagreed with termy's own.
          #
          # Everywhere else (ghostty, themed to catppuccin mocha by stylix)
          # keep the exact previous values, so that pairing is unchanged.
          #
          # Detection uses TERMY_TERM_PROGRAM, not TERM_PROGRAM: termy sets
          # TERM_PROGRAM=ghostty on purpose, to advertise Ghostty OSC progress
          # support to CLIs.
          #
          # This runs after conf.d, so it overrides fish's generated
          # fish_frozen_theme.fish and shadows the SETUVARs in fish_variables.
          if set -q TERMY_TERM_PROGRAM
            # Stylix's base16-fish integration (sourced above, from its own
            # generated block) repaints the whole terminal via OSC 4/10/11/12
            # on every shell start. That is how ghostty gets its catppuccin
            # palette -- its own config carries no colours -- but in termy it
            # overrides the app's theme from inside the shell, leaving the
            # cells catppuccin while the padding keeps termy's background.
            # Undo it here: 104 resets the palette, 110/111/112 the
            # foreground, background and cursor, so termy falls back to its
            # own theme and runtime theme switching works again.
            printf '\e]104\a\e]110\a\e]111\a\e]112\a'

            set -g fish_color_autosuggestion brblack
            set -g fish_color_comment brblack
            set -g fish_color_param normal
            set -g fish_color_search_match bryellow --background=brblack
            set -g fish_color_selection white --bold --background=brblack
          else
            set -g fish_color_autosuggestion 45475a
            set -g fish_color_comment 45475a
            set -g fish_color_param 585b70
            set -g fish_color_search_match bryellow --background=313244
            set -g fish_color_selection white --bold --background=313244
          end

          # Palette-name values, identical either way.
          set -g fish_color_normal normal
          set -g fish_color_command green
          set -g fish_color_keyword blue
          set -g fish_color_quote yellow
          set -g fish_color_redirection cyan
          set -g fish_color_end brblack
          set -g fish_color_error red
          set -g fish_color_operator blue
          set -g fish_color_escape yellow
          set -g fish_color_cwd green
          set -g fish_color_cwd_root red
          set -g fish_color_user brgreen
          set -g fish_color_host normal
          set -g fish_color_host_remote yellow
          set -g fish_color_status red
          set -g fish_color_cancel -r
          set -g fish_color_match --background=brblue
          set -g fish_color_history_current --bold
          set -g fish_color_valid_path --underline
          set -g fish_pager_color_completion normal
          set -g fish_pager_color_description yellow --dim
          set -g fish_pager_color_prefix white --bold
          set -g fish_pager_color_progress brwhite --background=cyan
          set -g fish_pager_color_selected_background -r

          ${lib.optionalString config.shell.brew.enable ''
            eval "$(/opt/homebrew/bin/brew shellenv)"
          ''}

          set -x DIRENV_LOG_FORMAT
          set -x TERM xterm-256color

          bind \t 'super-tab'

          ${lib.optionalString config.shell.fish.zellij.autoStart ''
            # Start or attach to Zellij session
            zellij-auto
          ''}
        '';
        shellInit = ''
          set --universal git_fish_git_status_command gstatus

          string match -q "$TERM_PROGRAM" "vscode"
          and . (code --locate-shell-integration-path fish)
          set -gx NIXOS_FLAKE ~/repos/nix

          # Use gh's existing auth for GitHub API
          if command -v gh &> /dev/null
            set -gx GITHUB_TOKEN (gh auth token 2>/dev/null)
          end
        '';
        functions = {
          __nr-rebuild = {
            description = "Internal: rebuild NixOS/Darwin config with given action (switch|boot)";
            body = ''
              set -l action $argv[1]
              set -l rest $argv[2..-1]

              set -l input
              set -l extra_flags

              if test (count $rest) -eq 0
                  if set -q NIXOS_DEFAULT_CONFIG; and test -n "$NIXOS_DEFAULT_CONFIG"
                      set input $NIXOS_DEFAULT_CONFIG
                  else
                      echo "Error: Configuration name is required (no argument given and NIXOS_DEFAULT_CONFIG is not set)"
                      echo "Usage: nr|nrb <config-name> [extra-flags]"
                      echo "Available configurations: desktop (d), gmk (g), rp4j (r), macbook (m), systematic (s), wsl (w)"
                      return 1
                  end
              else
                  set input $rest[1]
                  set extra_flags $rest[2..-1]
              end

              set -l config
              # Map short names to full configuration names
              switch $input
                  case d
                      set config "desktop"
                  case g
                      set config "gmk"
                  case r
                      set config "rp4j"
                  case m
                      set config "macbook"
                  case s
                      set config "systematic"
                  case w
                      set config "wsl"
                  case '*'
                      set config $input
              end

              if test "$config" = "macbook"
                  if test "$action" = "boot"
                      echo "Note: darwin-rebuild has no 'boot' action; falling back to 'switch'"
                  end
                  echo "Rebuilding Darwin configuration: $config"
                  # Limit both simultaneous derivations and workers per build.
                  sudo darwin-rebuild switch --flake $NIXOS_FLAKE#$config --max-jobs 1 --cores 4 $extra_flags
              else
                  echo "Rebuilding NixOS configuration ($action): $config"
                  sudo nixos-rebuild $action --flake $NIXOS_FLAKE#$config --max-jobs 1 --cores 4 $extra_flags
              end
            '';
          };
          nr = {
            description = "Rebuild NixOS configuration with flake (switch)";
            body = "__nr-rebuild switch $argv";
          };
          nrb = {
            description = "Rebuild NixOS configuration with flake (boot - apply at next reboot)";
            body = "__nr-rebuild boot $argv";
          };
          nu = {
            description = "Update flake inputs with concise, colorized output";
            body = ''
              # Parse arguments
              set -l verbose false
              for arg in $argv
                  if test "$arg" = "--verbose" -o "$arg" = "-v"
                      set verbose true
                  end
              end

              # Colors
              set -l blue (set_color blue)
              set -l green (set_color green)
              set -l yellow (set_color yellow)
              set -l cyan (set_color cyan)
              set -l magenta (set_color magenta)
              set -l red (set_color red)
              set -l bold (set_color --bold)
              set -l dim (set_color brblack)
              set -l reset (set_color normal)

              if test "$verbose" = "true"
                  # Verbose mode: show full output with colorization
                  fish -c "cd $NIXOS_FLAKE && nix flake update" 2>&1 | while read -l line
                      # Colorize different parts of the output
                      if string match -q "warning:*" -- $line
                          echo "$yellow$line$reset"
                      else if string match -q "error:*" -- $line
                          echo "$red$bold$line$reset"
                      else if string match -q "• Updated input*" -- $line
                          echo "$green$bold$line$reset"
                      else if string match -q "*'github:*" -- $line
                          # Extract and colorize the repo and dates
                          set -l repo (string match -r "github:([^/]+/[^/]+)" -- $line | tail -n 1)
                          set -l from_date (string match -r "\((\d{4}-\d{2}-\d{2})\)" -- $line | head -n 2 | tail -n 1)
                          set -l to_date (string match -r "\((\d{4}-\d{2}-\d{2})\)" -- $line | tail -n 1)

                          if string match -q "*→*" -- $line
                              echo "$dim  → $cyan$repo$reset $dim($from_date → $magenta$to_date$dim)$reset"
                          else
                              echo "$dim    $cyan$repo$reset $dim($from_date)$reset"
                          end
                      else
                          echo "$line"
                      end
                  end
              else
                  # Concise mode: only show updated inputs with clean formatting
                  echo "$bold$blue""Updating flake inputs...$reset"
                  echo ""

                  set -l output (fish -c "cd $NIXOS_FLAKE && nix flake update" 2>&1)
                  set -l update_status $status
                  set -l current_input ""
                  set -l has_errors false
                  set -l error_inputs

                  for line in $output
                      if string match -q "• Updated input*" -- $line
                          # Extract input name
                          set current_input (string replace -r "^• Updated input '([^']+)'.*" '$1' -- $line)

                          # Format with colors
                          echo "$green●$reset $bold$current_input$reset"
                      else if string match -q "*→*" -- $line
                          # Extract dates from the arrow line
                          set -l dates (string match -r "\((\d{4}-\d{2}-\d{2})\)" -- $line)
                          if test (count $dates) -ge 4
                              set -l from_date $dates[2]
                              set -l to_date $dates[4]
                              echo "$dim  $from_date$reset → $magenta$to_date$reset"
                          end
                      else if string match -q "error: input '*' has an override but no corresponding*" -- $line
                          # Extract the input name from the error
                          set -l failed_input (string replace -r "^error: input '([^']+)'.*" '$1' -- $line)
                          set has_errors true
                          set -a error_inputs $failed_input
                      else if string match -q "error:*input*'*'*" -- $line
                          # Generic input error - try to extract input name
                          set -l failed_input (string match -r "input '([^']+)'" -- $line)
                          if test (count $failed_input) -ge 2
                              set has_errors true
                              set -a error_inputs $failed_input[2]
                          end
                      else if string match -q "error:*" -- $line
                          set has_errors true
                      end
                  end

                  echo ""
                  if test "$has_errors" = "true"
                      if test (count $error_inputs) -gt 0
                          for ei in $error_inputs
                              echo "$red✗$reset $bold$ei$reset $red(failed)$reset"
                          end
                      else
                          echo "$red✗ Update completed with errors$reset $dim(run with -v for details)$reset"
                      end
                      echo ""
                      echo "$yellow⚠ Flake update completed with errors$reset $dim(run with -v for details)$reset"
                      return 1
                  else
                      echo "$dim✓ Flake update complete$reset"
                  end
              end
            '';
          };
          super-tab = {
            description =
              "Enhanced tab completion that opens repos when empty line";
            body = ''
              commandline --paging-mode && down-or-search && return

              set -l buf (commandline)
              if string match -q -r '^\s*$' -- $buf
                  repos cd
              else
                  commandline -f complete
                  commandline -f pager-toggle-search
              end
              commandline -f repaint
            '';
          };
          throttle-watch = {
            description = "Live CPU temp/clock monitor, highlights thermal throttle events";
            body = ''
              set -l tt /sys/devices/system/cpu/cpu*/thermal_throttle
              set -l pkg (path dirname /sys/class/hwmon/hwmon*/name 2>/dev/null | while read -l h
                  test (cat $h/name) = coretemp; and echo $h
              end)[1]
              if test (count $tt) -eq 0; or test -z "$pkg"
                  echo "throttle-watch: needs an Intel CPU (coretemp + thermal_throttle counters)" >&2
                  return 1
              end
              set -l prev (math (string join + (cat $tt/core_throttle_count $tt/package_throttle_count)))
              while true
                  set -l now (math (string join + (cat $tt/core_throttle_count $tt/package_throttle_count)))
                  set -l temp (math (cat $pkg/temp1_input) / 1000)
                  set -l mhz (math -s0 "("(string join + (cat /sys/devices/system/cpu/cpu*/cpufreq/scaling_cur_freq))")" / (count /sys/devices/system/cpu/cpu*/cpufreq) / 1000)
                  set -l line (printf "%s  pkg %3s°C  avg %4s MHz  throttle events %s" (date +%T) $temp $mhz $now)
                  if test $now -gt $prev
                      set_color --bold red; echo "$line  <-- THROTTLED (+"(math $now - $prev)")"; set_color normal
                  else if test $temp -ge 75
                      set_color yellow; echo $line; set_color normal
                  else
                      echo $line
                  end
                  set prev $now
                  sleep 1
              end
            '';
          };

          zellij-auto = {
            description =
              "Smart Zellij session management with terminal-specific sessions";
            body = ''
              # Skip if already in a Zellij session
              if set -q ZELLIJ
                  return
              end

              # Determine terminal type and session name
              set -l term_type "default"
              set -l is_visor false

              # Better terminal detection
              set -l term_cmd (ps -p $fish_pid -o ppid= | xargs ps -p -o comm= 2>/dev/null)

              # Get window title and TERM_PROGRAM for additional detection methods
              set -l term_program (echo $TERM_PROGRAM 2>/dev/null)
              set -l window_title (echo $KITTY_WINDOW_TITLE $WINDOW_TITLE $WEZTERM_PANE_TITLE 2>/dev/null)

              # Check for iTerm (case-insensitive)
              if set -q ITERM_SESSION_ID; or string match -qi "*iterm*" "$term_cmd"; or string match -qi "*iterm*" "$term_program"; or string match -qi "*iterm*" "$window_title"
                  set term_type "iterm"

                  # Check window dimensions for potential visor detection
                  # Visor is typically a short window at the top of the screen
                  # Adjust these values based on your visor's typical dimensions
                  set -l rows (tput lines)
                  set -l cols (tput cols)

                  if test "$rows" -lt 20
                      set is_visor true
                      set term_type "iterm-visor"
                  end

                  # Alternative: Detect by profile name if you set a specific profile for visor (case-insensitive)
                  if set -q ITERM_PROFILE; and string match -qi "*visor*" "$ITERM_PROFILE"
                      set is_visor true
                      set term_type "iterm-visor"
                  end
              end

              # Check for Ghostty (case-insensitive)
              # Multiple detection methods for better reliability
              if string match -qi "*ghostty*" "$term_cmd"; or string match -qi "*ghostty*" "$term_program"; or string match -qi "*ghostty*" "$window_title"
                  set term_type "ghostty"
              end

              # Check for Alacritty (case-insensitive)
              if string match -qi "*alacritty*" "$term_cmd"; or string match -qi "*alacritty*" "$term_program"; or string match -qi "*alacritty*" "$window_title"
                  set term_type "alacritty"
              end

              # Check for Kitty (case-insensitive)
              if string match -qi "*kitty*" "$term_cmd"; or set -q KITTY_WINDOW_ID; or string match -qi "*kitty*" "$term_program"; or string match -qi "*kitty*" "$window_title"
                  set term_type "kitty"
              end

              # Debug output to verify detection
              echo "Terminal detection: $term_type"
              if test "$is_visor" = "true"
                  echo "Detected as visor mode"
              end
              echo "Terminal command: $term_cmd"
              echo "TERM_PROGRAM: $term_program"
              echo "Window title: $window_title"
              echo "Window size: "(tput lines)" rows x "(tput cols)" columns"

              # Construct session name based on terminal type
              set -l session_name "$term_type-session"

              # List existing sessions
              set -l sessions (zellij ls 2>/dev/null)
              set -l session_exists (echo $sessions | grep -q "$session_name"; and echo "yes" || echo "no")

              # Debug: Show available sessions
              echo "Available Zellij sessions:"
              printf "%s\n" $sessions
              echo "Session '$session_name' exists: $session_exists"

              # Handle session creation or attachment
              if set -q ZELLIJ_CREATE_FORCED
                  # Force new session with unique name
                  set -l timestamp (date +%s)
                  zellij --session "$term_type-$timestamp"
              else if test "$session_exists" = "yes"
                  # Attach to existing session for this terminal type
                  echo "Attaching to existing $term_type session..."
                  echo "Attaching to session: $session_name"
                  zellij attach --create "$session_name"
              else
                  # Create new session for this terminal type
                  echo "Creating new $term_type session..."
                  echo "Creating new session: $session_name"
                  zellij --session "$session_name"
              end
            '';
          };
        };
        plugins = [
          # Enable a plugin (here grc for colorized command output) from nixpkgs
          {
            name = "grc";
            src = pkgs.fishPlugins.grc.src;
          }
          {
            name = "z";
            src = pkgs.fishPlugins.z.src;
          }
          {
            name = "puffer";
            src = pkgs.fishPlugins.puffer.src;
          }
          {
            name = "pure";
            src = pkgs.fishPlugins.pure.src;
          }
          {
            name = "fzf-fish";
            src = pkgs.fishPlugins.fzf-fish.src;
          }
          {
            name = "colored-man-pages";
            src = pkgs.fishPlugins.colored-man-pages.src;
          }
          {
            name = "colored-man-pages";
            src = pkgs.fishPlugins.colored-man-pages.src;
          }
          {
            name = "bass";
            src = pkgs.fishPlugins.bass.src;
          }
          # kpbaks
          {
            name = "autols";
            src = pkgs.fishPlugins.autols-fish.src;
          }
          {
            name = "ctrl-z";
            src = pkgs.fishPlugins.ctrl-z-fish.src;
          }
          {
            name = "git";
            src = pkgs.fishPlugins.git-fish.src;
          }
          {
            name = "border";
            src = pkgs.fishPlugins.border-fish.src;
          }
          {
            name = "what-changed";
            src = pkgs.fishPlugins.what-changed-fish.src;
          }
          {
            name = "peopletime";
            src = pkgs.fetchFromGitHub {
              owner = "kpbaks";
              repo = "peopletime.fish";
              rev = "d1239e3945163051e34683b48b93b63edc71bd88";
              sha256 = "sha256-J1L4v4/PV3kppfs/prCV1dVN2UW8l2I5Vw+RsijoyEk=";
            };
          }
        ];
      };
    };
  };
}
