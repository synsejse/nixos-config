{
  imports = [
    ./core/nix.nix
    ./core/boot.nix
    ./core/locale.nix
    ./core/networking.nix
    ./core/users.nix
    ./core/shell.nix
    ./core/system.nix

    ./hardware/nvidia.nix
    ./hardware/peripherals.nix

    ./desktop/plasma.nix
    ./desktop/kwallet.nix
    ./desktop/audio.nix
    ./desktop/activitywatch.nix
    ./desktop/discord-phoenix.nix
    ./desktop/t3-discord.nix

    ./virtualisation.nix
    ./gaming.nix
    ./eac.nix
    ./apps.nix
    ./coding
  ];
}
