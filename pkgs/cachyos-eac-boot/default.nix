# The two CachyOS pieces that sit in front of the EAC kernel at boot:
# systemd-boot signed by CachyOS, and the CachyOS EAC CA certificate that the
# firmware's Secure Boot database must contain for that signature (and the
# kernel's) to verify. Both are kept exactly as shipped.
{
  lib,
  stdenvNoCC,
  fetchurl,
  zstd,
  sbsigntool,
}:

let
  version = "262.2_1-1";
  signingKeyVersion = "1-2";

  # The CA certificate enrolled in this machine's Secure Boot database. The
  # firmware refuses anything signed under another one, so if CachyOS ever
  # replaces it, enroll the new certificate (see ../../modules/eac.nix) before
  # changing this.
  enrolledCaSha256 = "2decb6430e3ad1221a4e6fd32000297f13be51dc76ab76f41f26fe44c5e836ad";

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
  inherit version;

  srcs = [
    (fetchurl {
      urls = cachyosPackage "systemd-boot-cachyos-signed-${version}-x86_64.pkg.tar.zst";
      hash = "sha256-VVOov5qZydkkFEFOmRT7A1YIrr8AnDea8NNnJXqt/KY=";
    })
    (fetchurl {
      urls = cachyosPackage "cachyos-eac-signing-key-${signingKeyVersion}-any.pkg.tar.zst";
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

  # Refuse to build a boot loader that the firmware would not start.
  doInstallCheck = true;
  nativeInstallCheckInputs = [ sbsigntool ];
  installCheckPhase = ''
    runHook preInstallCheck
    if ! echo "${enrolledCaSha256}  $out/cachyos-eac-ca.der" | sha256sum --check --quiet; then
      echo "CachyOS replaced its EAC CA certificate. Enroll the new one before updating." >&2
      exit 1
    fi
    sbverify --cert $out/cachyos-eac-ca.crt $out/systemd-bootx64.efi
    runHook postInstallCheck
  '';

  meta = {
    description = "CachyOS-signed systemd-boot and the CachyOS EAC CA certificate";
    homepage = "https://wiki.cachyos.org/configuration/easy_anti_cheat/";
    license = lib.licenses.lgpl21Plus;
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
