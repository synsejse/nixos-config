{ options, pkgs, ... }:

{
  # Discord Phoenix (Discord's native Rust client) with Sunbird, installed per
  # user from https://sunbird.tools/:
  #
  #   nix shell nixpkgs#brotli -c sh -c 'curl -fsSL https://assets.sunbird.tools/plugins/install-discord.sh | sh'
  #
  # It puts Discord in ~/.local/opt/discord-phoenix and Sunbird's launcher in
  # ~/.local/share/sunbird. Both update themselves, so they stay outside the
  # Nix store, and nix-ld gives their prebuilt binaries the libraries they link
  # to or dlopen.
  programs.nix-ld.libraries =
    options.programs.nix-ld.libraries.default
    ++ (with pkgs; [
      # Audio
      alsa-lib
      libpulseaudio
      pipewire

      # Windowing and input
      libxkbcommon
      libx11
      libxcb
      libxcursor
      libxext
      libxfixes
      libxrandr
      wayland

      # Rendering and video decoding
      libglvnd
      libgbm
      vulkan-loader
      libva

      # Desktop integration
      dbus
      fontconfig
      glib
      gtk3
      udev
    ]);
}
