{ config, pkgs, ... }:

{
  nixpkgs.overlays = [
    (final: prev: {
      # LiquidBounce's embedded Chromium browser (MCEF) needs these libraries.
      prismlauncher = prev.prismlauncher.override {
        additionalLibs = with final; [
          libxi
          libxkbcommon
          glib
          nspr
          nss
          dbus
          at-spi2-atk
          at-spi2-core
          cups
          libxcomposite
          libxdamage
          libxfixes
          libgbm
          expat
          libxcb
          cairo
          pango
        ];
      };
    })
  ];

  # Windows synchronisation primitives for Proton and Wine, which use
  # /dev/ntsync when it exists. Nothing loads the module on its own. It comes
  # with the CachyOS EAC kernel, signed like the rest of it (./eac.nix).
  boot.kernelModules = [ "ntsync" ];

  programs = {
    steam = {
      enable = true;
      package = pkgs.steam.override {
        extraProfile = ''
          # Let every Steam VR game discover WiVRn's active OpenXR runtime.
          export PRESSURE_VESSEL_IMPORT_OPENXR_1_RUNTIMES=1
          # Let Windows games such as VRChat detect the local time zone.
          unset TZ
        '';
      };
    };
    gamemode.enable = true;
    appimage = {
      enable = true;
      binfmt = true;
      package = pkgs.appimage-run.override {
        extraPkgs = pkgs: [
          # osu! and other .NET AppImages need ICU.
          pkgs.icu
          # LiMusic bundles libgcrypt but expects this dependency from the host.
          pkgs.libgpg-error
          # The Epic Games Launcher runs GE-Proton directly in this environment,
          # without a Steam runtime; Wine needs GnuTLS for HTTPS and libunwind.
          pkgs.gnutls
          pkgs.libunwind
        ];
      };
    };
  };

  services.wivrn = {
    enable = true;
    openFirewall = true;
    autoStart = false;
    highPriority = true;
    steam.package = config.programs.steam.package;
    config = {
      enable = true;
      json.application = [
        pkgs.wayvr
        "--openxr"
      ];
    };
  };

  environment.systemPackages = [ pkgs.mangohud ];

  users.users.synse.packages = with pkgs; [
    heroic
    prismlauncher
  ];
}
