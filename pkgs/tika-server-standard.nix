# Apache Tika server 3.3.1: the runnable jar of the 3.x line, wrapped the way
# nixpkgs' tika package wraps its own build (the same JRE modules, the same
# --add-opens flags, tesseract on the PATH while OCR is on), so the NixOS
# module services.tika can run it through its package.override unchanged.
#
# Why a second package beside pkgs.tika (2027-01-01): paperless-ngx 3.6.2
# reads Office and e-mail files through tika-client 1.0.0, whose file calls
# are the multipart routes POST /tika/form/text and POST /tika/meta/form (a
# buffer goes as PUT /tika/text). Tika 4.x, nixpkgs' default, answers 404 on
# both multipart routes, so every Office and e-mail consume of Paperless
# failed its task. paperless-ngx's own compose files pair it with the Tika
# image 3.3.1.0 (docker/compose/docker-compose.ci-test.yml at v3.6.2).
#
# Lift: the day nixpkgs' paperless-ngx pairs with a Tika that serves its
# client's routes again. checks.paperless-tika-routes is what proves that on
# the built package.
#
# The hash is of the jar the Apache archive serves; its published .sha512 was
# compared before the hash was written down (2027-01-01).
{
  lib,
  stdenv,
  fetchurl,
  makeWrapper,
  runCommand,
  jdk17,
  jre17_minimal,
  tesseract,
  # services.tika overrides both. The 3.x server ships no GUI; the argument
  # exists so the override of the NixOS module applies unchanged.
  enableGui ? false,
  enableOcr ? true,
}:

let
  jdk = jre17_minimal.override {
    modules = [
      "java.base"
      "java.desktop"
      "java.logging"
      "java.management"
      "java.naming"
      "java.sql"
      "jdk.charsets"
    ];
    jdk = jdk17;
  };
  flags = "--add-opens java.base/jdk.internal.ref=ALL-UNNAMED --add-opens java.base/java.nio=ALL-UNNAMED";
  # The java the OCR bridge starts from the PATH carries the same flags.
  binPath = lib.makeBinPath (
    [
      (runCommand "jdk-tika" { nativeBuildInputs = [ makeWrapper ]; } ''
        makeWrapper ${jdk}/bin/java $out/bin/java --add-flags "${flags}"
      '')
    ]
    ++ lib.optionals enableOcr [ tesseract ]
  );
in
stdenv.mkDerivation (finalAttrs: {
  pname = "tika-server-standard";
  version = "3.3.1";

  src = fetchurl {
    url = "https://archive.apache.org/dist/tika/${finalAttrs.version}/tika-server-standard-${finalAttrs.version}.jar";
    sha256 = "755d252de43a1995151db3a25c825332d2f27371272c41459bb5b78e21b028bd";
  };

  dontUnpack = true;
  dontBuild = true;
  dontConfigure = true;

  nativeBuildInputs = [ makeWrapper ];

  installPhase = ''
    runHook preInstall

    install -Dm444 $src $out/share/tika/tika-server-standard-${finalAttrs.version}.jar
    makeWrapper ${jdk}/bin/java $out/bin/tika-server \
        --prefix PATH : ${binPath} \
        --add-flags "${flags} -jar $out/share/tika/tika-server-standard-${finalAttrs.version}.jar"

    runHook postInstall
  '';

  # The jar on its own, for checks that start it with flags of their own.
  passthru.jar = "${finalAttrs.finalPackage}/share/tika/tika-server-standard-${finalAttrs.version}.jar";

  meta = {
    description = "Apache Tika server, standard edition 3.3.1 (the release paperless-ngx 3.6.2 pairs with)";
    homepage = "https://tika.apache.org";
    license = lib.licenses.asl20;
    mainProgram = "tika-server";
    platforms = lib.platforms.unix;
    sourceProvenance = with lib.sourceTypes; [ binaryBytecode ];
  };
})
