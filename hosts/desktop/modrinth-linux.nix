{
  lib,
  stdenv,
  stdenvNoCC,
  fetchurl,
  autoPatchelfHook,
  dpkg,
  desktop-file-utils,
  cairo,
  dbus,
  gdk-pixbuf,
  glib,
  gtk3,
  libsoup_3,
  webkitgtk_4_1,
  modrinth-app-unwrapped,
}:
stdenvNoCC.mkDerivation rec {
  pname = "modrinth-app-unwrapped";
  version = "0.21.10";
  src = fetchurl {
    url = "https://github.com/modrinth/code/releases/download/v${version}/Modrinth.App_${version}_amd64.deb";
    hash = "sha256-8BFKS4IOnifzHn617Lub/ED8lVVXNft+2FIQrW9a0TU=";
  };

  nativeBuildInputs = [autoPatchelfHook dpkg desktop-file-utils];
  buildInputs = [cairo dbus gdk-pixbuf glib gtk3 libsoup_3 webkitgtk_4_1 stdenv.cc.cc.lib];

  dontUnpack = true;
  installPhase = ''
    runHook preInstall
    dpkg-deb -x "$src" unpacked
    mv unpacked/usr "$out"
    desktop-file-edit \
      --set-comment "Modrinth's game launcher" \
      --set-key=StartupNotify --set-value=true \
      --set-key=Categories --set-value="Game;ActionGame;AdventureGame;Simulation;" \
      --set-key=Keywords --set-value="game;minecraft;mc;" \
      --set-key=StartupWMClass --set-value=ModrinthApp \
      "$out/share/applications/Modrinth App.desktop"
    runHook postInstall
  '';

  meta = {
    inherit (modrinth-app-unwrapped.meta) description longDescription homepage license mainProgram;
    platforms = ["x86_64-linux"];
    sourceProvenance = [lib.sourceTypes.binaryNativeCode];
  };
}
