{ pkgs, ... }:

{
  users.users.synse = {
    shell = pkgs.fish;
    isNormalUser = true;
    autoSubUidGidRange = true;
    description = "synse";
    extraGroups = [
      "wheel"
      "input"
    ];
  };

  security.sudo.execWheelOnly = true;
}
