# The two CachyOS pieces that sit in front of the EAC kernel at boot:
# systemd-boot signed by CachyOS, and the CachyOS EAC CA certificate that the
# firmware's Secure Boot database must contain for that signature (and the
# kernel's) to verify. Both are kept exactly as shipped.
{
  lib,
  stdenvNoCC,
  fetchurl,
  zstd,
}:

let
  # The mirror only carries the newest release; a release moves to the
  # archive once it has been superseded. Ask the archive first: the mirror
  # answers for a missing file with a web page instead of an error, so Nix
  # would take that for the download and never try the next URL.
  cachyosPackage = file: [
    "https://archive.cachyos.org/archive/cachyos/${file}"
    "https://mirror.cachyos.org/repo/x86_64/cachyos/${file}"
  ];
in
stdenvNoCC.mkDerivation {
  pname = "cachyos-eac-boot";
  version = "262.2_1-1";

  srcs = [
    (fetchurl {
      urls = cachyosPackage "systemd-boot-cachyos-signed-262.2_1-1-x86_64.pkg.tar.zst";
      hash = "sha256-VVOov5qZydkkFEFOmRT7A1YIrr8AnDea8NNnJXqt/KY=";
    })
    (fetchurl {
      urls = cachyosPackage "cachyos-eac-signing-key-1-2-any.pkg.tar.zst";
      hash = "sha256-qnr47+0KwggYoPxCMiFQckI3arqzJJusQVJN3ztLxI0=";
    })
  ];

  nativeBuildInputs = [ zstd ];

  sourceRoot = ".";
  unpackPhase = ''
    runHook preUnpack
    for src in $srcs; do tar --zstd -xf "$src" usr; done
    runHook postUnpack
  '';

  dontConfigure = true;
  dontBuild = true;
  dontFixup = true;

  installPhase = ''
    runHook preInstall
    install -Dm644 usr/lib/systemd/boot/efi/systemd-bootx64.efi.signed $out/systemd-bootx64.efi
    install -Dm644 usr/share/cachyos-eac/cachyos-eac-ca.der $out/cachyos-eac-ca.der
    install -Dm644 usr/share/cachyos-eac/cachyos-eac-ca.crt $out/cachyos-eac-ca.crt
    runHook postInstall
  '';

  meta = {
    description = "CachyOS-signed systemd-boot and the CachyOS EAC CA certificate";
    homepage = "https://wiki.cachyos.org/configuration/easy_anti_cheat/";
    license = lib.licenses.lgpl21Plus;
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
