{ pkgs, ... }:

{
  # Discord Phoenix, Discord's native client, unmodified. It needs full Nitro
  # while Discord has it in early access. Discord makes each build stop working
  # 14 days after it was made, so run `nix run /etc/nixos#update` at least that
  # often.
  users.users.synse.packages = [ pkgs.discord-phoenix ];
}
