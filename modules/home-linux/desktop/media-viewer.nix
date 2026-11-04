{
  config,
  lib,
  pkgs,
  ...
}: let
  mpv = config.programs.mpv.finalPackage;

  imageTypes = map (t: "image/${t}") [
    "jpeg"
    "png"
    "gif"
    "webp"
    "avif"
    "heic"
    "heif"
    "jxl"
    "bmp"
    "tiff"
    "qoi"
  ];
  videoTypes = map (t: "video/${t}") [
    "mp4"
    "webm"
    "x-matroska"
    "quicktime"
    "x-msvideo"
    "mpeg"
    "ogg"
    "x-flv"
    "3gpp"
    "x-m4v"
  ];

  # Keeps the niri column width matched to each file's aspect ratio.
  niriFit = pkgs.mpvScripts.buildLua {
    pname = "niri-fit";
    version = "0";
    src = ./mpv-niri-fit;
  };

  # Open a directory (default: cwd) straight into the thumbnail gallery.
  mvi = pkgs.writeShellScriptBin "mvi" ''
    exec ${mpv}/bin/mpv --player-operation-mode=pseudo-gui \
      --script-opts-append=playlist-view-start_on_mpv_startup=yes \
      -- "''${@:-.}"
  '';
in {
  options.desktop.media-viewer.enable =
    lib.mkEnableOption "mpv as a combined image and video viewer with a gallery";

  config = lib.mkIf config.desktop.media-viewer.enable {
    programs.mpv = {
      enable = true;
      scripts = with pkgs.mpvScripts; [
        uosc
        thumbfast
        (mpv-gallery-view.override {extraThumbgens = 3;})
        mpv-image-viewer.image-positioning
        niriFit
      ];

      config = {
        # uosc replaces the stock OSC and draws its own window controls
        osc = "no";
        osd-bar = "no";
        border = "no";
        background = "color";
        keep-open = "yes";

        # Full screen height, width from the aspect ratio (niri rule lets
        # mpv choose its own column width)
        autofit = "100%x100%";
        # Accept the size niri gives instead of growing to keep the aspect,
        # which pushed tall images past the bottom of the screen
        keepaspect-window = "no";
        # Later files are resized by niri-fit; mpv's own resize request would
        # race it with a full-screen height
        auto-window-resize = "no";

        # Opening one file loads every image and video next to it
        autocreate-playlist = "filter";
        directory-filter-types = "video,image";
        image-display-duration = "inf";

        # Don't carry zoom/pan/rotation over to the next file
        reset-on-next-file = "video-zoom,video-pan-x,video-pan-y,video-rotate";
      };

      profiles."extension.gif".loop-file = "inf";

      bindings = {
        RIGHT = "playlist-next";
        LEFT = "playlist-prev";
        "Shift+RIGHT" = "seek 5";
        "Shift+LEFT" = "seek -5";
        WHEEL_UP = "script-message cursor-centric-zoom 0.1";
        WHEEL_DOWN = "script-message cursor-centric-zoom -0.1";
        MBTN_LEFT = "script-binding drag-to-pan";
        "0" = "no-osd set video-zoom 0; no-osd set video-pan-x 0; no-osd set video-pan-y 0";
        r = "script-message rotate-video 90";
      };

      scriptOpts.playlist-view = {
        # Default thumbnailer shells out to ffmpeg; mpv is always available
        generate_thumbnails_with_mpv = "yes";
      };
    };

    home.packages = [mvi];

    xdg.desktopEntries.media-viewer = {
      name = "Media Viewer";
      genericName = "Image and Video Viewer";
      exec = "${mpv}/bin/mpv --player-operation-mode=pseudo-gui -- %U";
      icon = "mpv";
      categories = ["AudioVideo" "Graphics" "Viewer"];
      mimeType = imageTypes ++ videoTypes;
    };

    # mimeapps.list stays mutable (see cosmic-files.nix), so only set these
    home.activation.mediaViewerDefault = lib.hm.dag.entryAfter ["writeBoundary"] ''
      run ${pkgs.xdg-utils}/bin/xdg-mime default media-viewer.desktop ${lib.concatStringsSep " " (imageTypes ++ videoTypes)}
    '';
  };
}
