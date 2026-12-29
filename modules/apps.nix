{
  options,
  pkgs,
  inputs,
  ...
}:

let
  system = pkgs.stdenv.hostPlatform.system;
  spicePkgs = inputs.spicetify-nix.legacyPackages.${system};
in
{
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

  # T3 Code renders pages in a Chrome it downloads to ~/.t3/tools. That needs
  # these on top of nix-ld's defaults; `t3 browser setup` only knows apt.
  programs.nix-ld.libraries =
    options.programs.nix-ld.libraries.default
    ++ (with pkgs; [
      alsa-lib
      at-spi2-core
      dbus
      expat
      glib
      libgbm
      libx11
      libxcb
      libxcomposite
      libxdamage
      libxext
      libxfixes
      libxkbcommon
      libxrandr
      nspr
      nss
    ]);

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
