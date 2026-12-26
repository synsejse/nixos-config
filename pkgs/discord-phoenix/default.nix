# Discord Phoenix, Discord's native client, from Discord's own stable channel.
# Trimmed from https://github.com/NixOS/nixpkgs/pull/600743; switch to the
# nixpkgs package once that is merged.
{
  lib,
  buildFHSEnv,
  runCommand,
  fetchurl,
  makeDesktopItem,
  brotli,
  python3,
  dconf,
}:

let
  pname = "discord-phoenix";
  version = "2.0.102204";

  # Discord's window and notifications use this ID.
  appId = "com.discord.libdiscord";

  src = fetchurl {
    name = "${pname}-${version}.distro";
    url = "https://stable.dl2.discordapp.net/distro/phoenix/stable/linux/x64/${version}/full.distro";
    hash = "sha256-XAfeyagvi1UQsdkOlftxzgU7LABnoKeyPztHaPYBpGs=";
  };

  meta = {
    description = "Discord's native desktop client";
    homepage = "https://discord.com/";
    license = lib.licenses.unfree;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = pname;
  };

  # The files stay as Discord ships them, since the client checks their hashes.
  payload =
    runCommand "${pname}-payload-${version}"
      {
        inherit pname version meta;
        nativeBuildInputs = [
          brotli
          python3
        ];
      }
      ''
        mkdir -p "$out"
        brotli -dc ${src} | tar -xf - --strip-components=1 -C "$out" files
        test -x "$out/bin/discord-phoenix"

        # The icon only exists inside the executable, among other PNGs.
        icons="$out/share/icons/hicolor/256x256/apps"
        mkdir -p "$icons"
        python3 - "$out/bin/discord-phoenix" "$icons/${appId}.png" <<'PY'
        import hashlib
        import mmap
        import re
        import sys
        from pathlib import Path

        ICON = "dcc1ecc14eef35bd1e518b9e1e1aaa0babe60bdf462d69d53de94d1b02f2d0fd"
        header = rb"\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR" + (256).to_bytes(4, "big") * 2
        with open(sys.argv[1], "rb") as f, mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ) as host:
            for match in re.finditer(header + rb".*?IEND\xaeB\x60\x82", host, re.DOTALL):
                if hashlib.sha256(match[0]).hexdigest() == ICON:
                    Path(sys.argv[2]).write_bytes(match[0])
                    break
            else:
                print("warning: Discord Phoenix's icon has changed; leaving it out", file=sys.stderr)
        PY
      '';

  desktopItem = makeDesktopItem {
    name = appId;
    desktopName = "Discord";
    genericName = "Instant Messenger";
    exec = "${pname} %u";
    icon = appId;
    mimeTypes = [ "x-scheme-handler/discord" ];
    startupWMClass = appId;
    categories = [
      "Network"
      "InstantMessaging"
    ];
  };

  # The FHS root hides the host's themes, fonts and spelling dictionaries.
  hostData = [
    "cursors"
    "fonts"
    "hunspell"
    "icons"
    "myspell"
    "pixmaps"
  ];
in
buildFHSEnv {
  inherit pname version meta;

  passthru = { inherit payload src; };

  runScript = "${payload}/bin/discord-phoenix";

  targetPkgs =
    p: with p; [
      # Linked by the client and its CEF helpers
      alsa-lib
      at-spi2-core
      cairo
      cups.lib
      dbus.lib
      expat
      libgbm
      libx11
      libxcomposite
      libxdamage
      libxext
      libxfixes
      libxkbcommon
      libxrandr
      nspr
      nss
      pango
      systemdLibs

      # Opened by name at runtime
      curl.out
      fontconfig
      gdk-pixbuf
      glib
      gst_all_1.gst-plugins-bad
      gst_all_1.gst-plugins-base
      gst_all_1.gstreamer
      gtk3
      krb5.lib
      libglvnd
      libpulseaudio
      libva
      libxcb
      libxcursor
      pciutils
      pipewire
      speechd-minimal
      vulkan-loader
      wayland

      # Plugins, data and tools
      glib-networking
      gst_all_1.gst-libav
      gst_all_1.gst-plugins-good
      gsettings-desktop-schemas
      mesa
      shared-mime-info
      tzdata.out
      xkeyboard-config
      xdg-utils
      zenity
    ];

  profile = ''
    # Discord reads only the first link, not the FHS environment's indirection.
    if [[ -L /.host-etc/localtime ]]; then
      ln -sfn "$(readlink /.host-etc/localtime)" /etc/localtime
    fi
    export TZDIR=/usr/share/zoneinfo
    # Keep dconf's giomodule.cache separate from glib-networking's.
    export GIO_EXTRA_MODULES=${dconf.lib}/lib/gio/modules:/usr/lib/gio/modules''${GIO_EXTRA_MODULES:+:$GIO_EXTRA_MODULES}
  '';

  # Mount points under the read-only /usr.
  extraBuildCommands = ''
    for dir in ${lib.escapeShellArgs hostData}; do
      mkdir -p "$out/usr/share/$dir"
    done
  '';
  extraBwrapArgs = map (dir: "--ro-bind-try /usr/share/${dir} /usr/share/${dir}") hostData;

  extraInstallCommands = ''
    mkdir -p "$out/share"
    ln -s ${desktopItem}/share/applications "$out/share/applications"
    ln -s ${payload}/share/icons "$out/share/icons"
    ln -s ${payload}/share/doc "$out/share/doc"
  '';
}
