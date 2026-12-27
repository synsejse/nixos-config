# CachyOS's prebuilt Easy Anti-Cheat kernel, repackaged byte for byte.
#
# This kernel cannot be built from source here. Easy Anti-Cheat Linux v2 only
# accepts a kernel image signed by a key Epic recognises (the CachyOS EAC CA),
# and the modules are signed with a throwaway key generated during CachyOS's
# build and compiled into that image. vmlinuz and every .ko.zst must therefore
# stay exactly as CachyOS shipped them: nothing is stripped, patched or
# re-signed, and out-of-tree modules built by Nix cannot load.
{
  lib,
  stdenv,
  stdenvNoCC,
  fetchurl,
  runCommand,
  zstd,
  kmod,
  sbsigntool,
  cachyos-eac-boot,
  # Passed by NixOS's boot.kernelPackages override. A prebuilt kernel cannot
  # honour patches or a randstruct seed, so they are accepted and ignored.
  randstructSeed ? "",
  kernelPatches ? [ ],
  features ? { },
}:

let
  version = "7.3.9";
  pkgrel = "1";
  modDirVersion = "${version}-${pkgrel}-cachyos-eac";

  # The mirror only carries the newest release; a release moves to the
  # archive once it has been superseded. Ask the archive first: the mirror
  # answers for a missing file with a web page instead of an error, so Nix
  # would take that for the download and never try the next URL.
  cachyosPackage = file: [
    "https://archive.cachyos.org/archive/cachyos/${file}"
    "https://mirror.cachyos.org/repo/x86_64/cachyos/${file}"
  ];

  src = fetchurl {
    urls = cachyosPackage "linux-cachyos-eac-${version}-${pkgrel}-x86_64.pkg.tar.zst";
    hash = "sha256-JaghjkGuXOTRzRzD6GvsHj2mEIbxEf8udTNBuUBxjHs=";
  };

  # Only used for .config and System.map.
  headers = fetchurl {
    urls = cachyosPackage "linux-cachyos-eac-headers-${version}-${pkgrel}-x86_64.pkg.tar.zst";
    hash = "sha256-Ox0HmJlqeC9ym6cBy+F0kgIYy1oE5ZSG8ouDdy/Uvow=";
  };

  buildFiles =
    runCommand "linux-cachyos-eac-${version}-build-files" { nativeBuildInputs = [ zstd ]; }
      ''
        mkdir -p $out
        tar --zstd -xf ${headers} -C $out --strip-components=5 \
          usr/lib/modules/${modDirVersion}/build/.config \
          usr/lib/modules/${modDirVersion}/build/System.map
      '';

  # Same shape as nixpkgs' manual-config.nix, so NixOS modules can query it.
  configAttrs =
    import
      (runCommand "linux-cachyos-eac-${version}-config.nix" { } ''
        echo "{" > "$out"
        while IFS='=' read -r key val; do
          [ "x''${key#CONFIG_}" != "x$key" ] || continue
          no_firstquote="''${val#\"}"
          echo '  "'"$key"'" = "'"''${no_firstquote%\"}"'";' >> "$out"
        done < ${buildFiles}/.config
        echo "}" >> "$out"
      '').outPath;

  config =
    let
      attrName = attr: "CONFIG_" + attr;
    in
    {
      isSet = attr: builtins.hasAttr (attrName attr) configAttrs;
      getValue = attr: if config.isSet attr then builtins.getAttr (attrName attr) configAttrs else null;
      isYes = attr: (config.getValue attr) == "y";
      isNo = attr: (config.getValue attr) == "n";
      isModule = attr: (config.getValue attr) == "m";
      isEnabled = attr: (config.isModule attr) || (config.isYes attr);
      isDisabled = attr: (!(config.isSet attr)) || (config.isNo attr);
    }
    // configAttrs;
in
stdenvNoCC.mkDerivation {
  pname = "linux-cachyos-eac";
  inherit version src;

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

    # NixOS looks for the image at the top of the package.
    mv $out/lib/modules/${modDirVersion}/vmlinuz $out/bzImage
    cp ${buildFiles}/System.map $out/System.map
    cp ${buildFiles}/.config $out/config

    # pacman runs depmod in a hook; do the same here. nixpkgs' module
    # aggregator also expects a modules.cer, which only matters for
    # out-of-tree modules and so stays empty.
    touch $out/lib/modules/${modDirVersion}/modules.cer
    depmod -b $out -F $out/System.map ${modDirVersion}

    runHook postInstall
  '';

  # The firmware only starts this kernel if it is signed under the CachyOS
  # EAC CA that was enrolled in the Secure Boot database. Refuse to build
  # anything else, such as a release signed after a certificate change, so an
  # update can never install a kernel that would not boot.
  doInstallCheck = true;
  nativeInstallCheckInputs = [ sbsigntool ];
  installCheckPhase = ''
    runHook preInstallCheck
    sbverify --cert ${cachyos-eac-boot}/cachyos-eac-ca.crt $out/bzImage
    runHook postInstallCheck
  '';

  passthru = {
    inherit
      modDirVersion
      config
      randstructSeed
      kernelPatches
      ;
    configfile = "${buildFiles}/.config";
    target = "bzImage";
    buildDTBs = false;
    isLTS = false;
    isZen = false;
    isHardened = false;
    isLibre = false;
    # Out-of-tree modules are impossible, but linuxPackagesFor reads this.
    inherit stdenv;
    kernelOlder = lib.versionOlder version;
    kernelAtLeast = lib.versionAtLeast version;
    features = {
      efiBootStub = true;
      ia32Emulation = true;
      netfilterRPFilter = true;
    }
    // features;
  };

  meta = {
    description = "CachyOS kernel signed for Easy Anti-Cheat Linux v2 (prebuilt)";
    homepage = "https://wiki.cachyos.org/configuration/easy_anti_cheat/";
    license = lib.licenses.gpl2Only;
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
