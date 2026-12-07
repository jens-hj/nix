{
  config,
  lib,
  pkgs,
  ...
}: let
  # Plain mpv: the configured one carries the gallery/uosc scripts, which
  # only slow down a live camera view
  mpv = "${pkgs.mpv}/bin/mpv";

  # One low-latency window per connected camera; q closes a window.
  cams = pkgs.writeShellScriptBin "cams" ''
    view() {
      ${mpv} --no-config --really-quiet --profile=low-latency --untimed \
        --no-audio --osc=no --wayland-app-id=cams --title="$name" \
        "$@" "av://v4l2:$dev"
    }

    for sys in /sys/class/video4linux/video*; do
      [ -e "$sys" ] || continue
      # index > 0 are the metadata nodes of the same camera
      [ "$(cat "$sys/index")" = 0 ] || continue
      # Skip loopback devices (OBS virtual camera)
      case "$(readlink -f "$sys")" in */virtual/*) continue ;; esac

      dev="/dev/''${sys##*/}"
      name="$(cat "$sys/name")"
      (
        # MJPEG gives full resolution and frame rate; cameras without it
        # fail to open (exit 2) and fall back to their raw format
        view --demuxer-lavf-o=input_format=mjpeg
        [ $? -eq 2 ] && view
      ) &
    done
    wait
  '';
in {
  options.desktop.cams.enable =
    lib.mkEnableOption "cams, a live view of every connected camera";

  config = lib.mkIf config.desktop.cams.enable {
    home.packages = [cams];

    xdg.desktopEntries.cams = {
      name = "Cameras";
      genericName = "Camera Viewer";
      exec = "${cams}/bin/cams";
      icon = "camera-web";
      categories = ["AudioVideo" "Video"];
    };
  };
}
