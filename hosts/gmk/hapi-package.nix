{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
}:
stdenv.mkDerivation {
  pname = "hapi";
  version = "0.30.7";
  src = fetchurl {
    url = "https://github.com/tiann/hapi/releases/download/v0.30.7/hapi-linux-x64-baseline.tar.gz";
    sha256 = "d405bd3e592d6444089884cf5b97640eecfdcd8ad37ab06a8e5611f1811c8a41";
  };
  nativeBuildInputs = [autoPatchelfHook];
  sourceRoot = ".";
  dontConfigure = true;
  dontBuild = true;
  # Bun's embedded application must survive ELF fixup unchanged.
  dontStrip = true;
  installPhase = ''
    runHook preInstall
    install -Dm755 hapi $out/bin/hapi
    runHook postInstall
  '';
  meta = {
    description = "Remote control for coding agents with a self-hosted hub";
    homepage = "https://hapi.run";
    license = lib.licenses.agpl3Only;
    platforms = ["x86_64-linux"];
    mainProgram = "hapi";
  };
}
