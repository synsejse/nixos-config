{ pkgs, ... }:

{
  programs = {
    fish.enable = true;
    starship.enable = true;
    gnupg.agent = {
      enable = true;
      enableSSHSupport = true;
      pinentryPackage = pkgs.pinentry-qt;
      settings = {
        allow-preset-passphrase = "";
        # Effectively the entire login session (68 years); zero disables caching.
        default-cache-ttl = 2147483647;
        max-cache-ttl = 2147483647;
        default-cache-ttl-ssh = 2147483647;
        max-cache-ttl-ssh = 2147483647;
      };
    };
  };

  environment.systemPackages = with pkgs; [
    python3
    btop
    fastfetch
    git
    gh
    scrcpy
    dmg2img
    tealdeer
  ];

  # tealdeer (`tldr`): once `tldr --update` has fetched the pages, refresh them monthly.
  environment.etc."tealdeer/config.toml".text = ''
    [updates]
    auto_update = true
    auto_update_interval_hours = 720
  '';
  environment.variables.TEALDEER_CONFIG_DIR = "/etc/tealdeer";
}
