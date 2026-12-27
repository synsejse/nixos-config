{
  lib,
  pkgs,
  inputs,
  ...
}:

let
  system = pkgs.stdenv.hostPlatform.system;
  spicePkgs = inputs.spicetify-nix.legacyPackages.${system};
in
{
  nixpkgs.overlays = [
    (
      final: prev:
      let
        fixed =
          prev.gnustep-base.version != "1.29.0"
          || lib.any (patch: lib.hasInfix "bace6f54fd5f" "${patch}") prev.gnustep-base.patches;
      in
      {
        # unar needs gnustep-base, which doesn't build with Clang 23. These are
        # the patches of https://github.com/NixOS/nixpkgs/pull/607236, left out
        # once nixpkgs has them. Remove this then.
        gnustep-base =
          if fixed then
            prev.gnustep-base
          else
            prev.gnustep-base.overrideAttrs (old: {
              patches = old.patches ++ [
                (final.fetchpatch {
                  url = "https://github.com/gnustep/libs-base/commit/bace6f54fd5fb882cb3adc79c87cc82d5c6d9c70.patch";
                  hash = "sha256-+dYOpMulyB2A4O2yILrE0EhrerEmhmN1jY4xwgdxcYo=";
                })
                (final.fetchpatch {
                  url = "https://github.com/gnustep/libs-base/commit/4a61eee44f537e5f83f68d447c29a6e5b6e40fdc.patch";
                  hash = "sha256-f3v4JxHnUnIoyfecXx4B051OKyWXLLpHrUZbP9N4WYI=";
                })
              ];
            });

        # The build script looks for nvtop where the current Cargo puts it, and
        # downloads it when it isn't there. Does nothing once nixpkgs has
        # https://github.com/NixOS/nixpkgs/pull/607267. Remove this then.
        mission-center = prev.mission-center.overrideAttrs (old: {
          postPatch =
            lib.replaceStrings
              [ "/debug/build/native/nvtop-src" ]
              [ "/debug/build/magpie-platform-linux/native/nvtop-src" ]
              old.postPatch;
        });
      }
    )
  ];

  users.users.synse.packages = with pkgs; [
    mocktail
    mocktail-vr
    saidler-vpn
    ghostty
    spicetify-cli
    mission-center
    qbittorrent
    t3code

    # Archive tools
    arj
    lrzip
    p7zip
    rar
    unar
    unrar
    unzip
    zip
  ];

  environment.systemPackages = [
    inputs.ardia.packages.${system}.ardia
    pkgs.mpv
    # With the tools for every file system it can handle. System-wide so that
    # polkit finds the policy that lets it start as root.
    pkgs.gparted-full
  ];

  programs.spicetify = {
    enable = true;
    experimentalFeatures = true;
    theme = spicePkgs.themes.default // {
      # Marketplace only installs themes when this is the active theme name.
      name = "marketplace";
      injectCss = true;
      replaceColors = true;
      injectThemeJs = true;
    };
    enabledExtensions = with spicePkgs.extensions; [
      fullAppDisplay
      keyboardShortcut
    ];
    enabledCustomApps = [
      spicePkgs.apps.marketplace
    ];
  };

  systemd.user.services."app-com.mitchellh.ghostty" = {
    overrideStrategy = "asDropin";
    # Inherit the desktop PATH instead of NixOS's minimal service PATH.
    enableDefaultPath = false;
  };
}
