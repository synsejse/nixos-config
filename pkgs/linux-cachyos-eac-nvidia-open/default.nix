# NVIDIA's open kernel modules, built and signed by CachyOS together with
# linux-cachyos-eac.
#
# That kernel only loads modules signed with the key of its own build, so the
# modules can't be built by Nix. They have to come from the same release as the
# kernel, and the driver's libraries have to be of the same version as they are.
{
  lib,
  stdenvNoCC,
  fetchurl,
  zstd,
  kmod,
  linux-cachyos-eac,
}:

let
  inherit (linux-cachyos-eac) modDirVersion;
  # "7.3.9-1" of "7.3.9-1-cachyos-eac"
  release = lib.removeSuffix "-cachyos-eac" modDirVersion;
  file = "linux-cachyos-eac-nvidia-open-${release}-x86_64.pkg.tar.zst";
in
stdenvNoCC.mkDerivation {
  pname = "linux-cachyos-eac-nvidia-open";
  # The driver's version, not the kernel's.
  version = "620.85.02";

  src = fetchurl {
    # Archive first, see ../linux-cachyos-eac.
    urls = [
      "https://archive.cachyos.org/archive/cachyos/${file}"
      "https://mirror.cachyos.org/repo/x86_64/cachyos/${file}"
    ];
    hash = "sha256-dxkaQCSfpNBEEHbJ/JqpIvf8Daun8lU8y2XF8hmeSUw=";
  };

  nativeBuildInputs = [
    zstd
    kmod
  ];

  sourceRoot = ".";
  unpackPhase = ''
    runHook preUnpack
    tar --zstd -xf $src usr/lib/modules
    runHook postUnpack
  '';

  dontConfigure = true;
  dontBuild = true;
  # Any fixup (strip, patchelf) would invalidate the signatures.
  dontFixup = true;

  installPhase = ''
    runHook preInstall
    mkdir -p $out/lib
    cp -a usr/lib/modules $out/lib/modules

    # nixpkgs' module aggregator wants a certificate for every module from
    # outside of the kernel. These are signed with the kernel's own key, which
    # the kernel already knows, so the files stay empty.
    for module in $out/lib/modules/${modDirVersion}/extramodules/*.ko.zst; do
      touch "''${module%.zst}.cer"
    done

    runHook postInstall
  '';

  # A kernel update without its modules, or modules of another driver version,
  # would only show as a black screen after the next start.
  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    module=$out/lib/modules/${modDirVersion}/extramodules/nvidia.ko.zst
    [ "$(modinfo -F version $module)" = "$version" ]
    [ "$(modinfo -F vermagic $module | cut -d' ' -f1)" = "${modDirVersion}" ]
    runHook postInstallCheck
  '';

  meta = {
    description = "NVIDIA open kernel modules signed for linux-cachyos-eac (prebuilt)";
    homepage = "https://github.com/CachyOS/linux-cachyos";
    license = with lib.licenses; [
      mit
      gpl2Only
    ];
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
