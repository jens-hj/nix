{
  lib,
  rustPlatform,
  fetchFromGitHub,
  pkg-config,
  makeWrapper,
  wayland,
  openssh,
}:
rustPlatform.buildRustPackage rec {
  pname = "pastehop";
  version = "0.4.1";

  src = fetchFromGitHub {
    owner = "shantanugoel";
    repo = "pastehop";
    tag = "v${version}";
    hash = "sha256-A3uQqjIrNOFYvCBQ6NiJ5GNI0VT+cU4pDrPRwUyx5bI=";
  };

  # Upstream builds arboard without Wayland support, so on niri it only sees
  # the XWayland clipboard and misses screenshots. Enable wlr-data-control.
  postPatch = ''
    substituteInPlace Cargo.toml \
      --replace-fail 'arboard = "3.6"' 'arboard = { version = "3.6", features = ["wayland-data-control"] }'
    cp ${./pastehop-Cargo.lock} Cargo.lock
  '';

  cargoLock.lockFile = ./pastehop-Cargo.lock;

  nativeBuildInputs = [pkg-config makeWrapper];
  buildInputs = [wayland];

  # Tests touch the clipboard / ssh, which the sandbox has neither of.
  doCheck = false;

  # ph shells out to ssh/scp for uploads.
  postInstall = ''
    wrapProgram $out/bin/ph --prefix PATH : ${lib.makeBinPath [openssh]}
  '';

  meta = {
    description = "Paste local images and files into remote terminal AI agent sessions over SSH";
    homepage = "https://github.com/shantanugoel/pastehop";
    license = lib.licenses.mit;
    mainProgram = "ph";
    platforms = lib.platforms.linux;
  };
}
