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
        # Keys are local (unlocked via KWallet); probing USB devices for smartcards
        # can wedge gpg-agent's SSH socket if any USB device stalls in the kernel.
        disable-scdaemon = "";
        # Effectively the entire login session (68 years); zero disables caching.
        default-cache-ttl = 2147483647;
        max-cache-ttl = 2147483647;
        default-cache-ttl-ssh = 2147483647;
        max-cache-ttl-ssh = 2147483647;
      };
    };
  };

  environment.systemPackages = with pkgs; [
    # Its documentation doesn't build without this. Changes nothing once nixpkgs
    # has https://github.com/NixOS/nixpkgs/pull/607275. Remove it then.
    (
      python3
      // {
        doc = python3.doc.overrideAttrs { preBuildSphinx = "ln -s Doc/tools tools"; };
      }
    )
    btop
    fastfetch
    git
    gh
    forgejo-cli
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
