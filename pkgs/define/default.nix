{ lib, stdenv }:

stdenv.mkDerivation {
  pname = "define";
  version = "0.1.0";

  src = ./.;

  dontConfigure = true;

  buildPhase = ''
    runHook preBuild
    $CC -O2 -Wall -Wextra -o define define.c -framework CoreServices
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 define $out/bin/define
    runHook postInstall
  '';

  meta = {
    description = "Offline word lookup through macOS Dictionary Services";
    platforms = lib.platforms.darwin;
    mainProgram = "define";
  };
}
