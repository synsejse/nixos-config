{ pkgs, ... }:

{
  boot = {
    # CachyOS's prebuilt, signed kernel; required by ../eac.nix.
    kernelPackages = pkgs.linuxPackages_cachyos-eac;
    tmp = {
      useTmpfs = false;
      cleanOnBoot = true;
    };

    loader = {
      # Writes the menu entries; ../eac.nix swaps in the signed loader.
      systemd-boot = {
        enable = true;
        configurationLimit = 5;
      };
      efi.canTouchEfiVariables = true;
    };
  };

  # Manages this machine's Secure Boot keys in /var/lib/sbctl.
  environment.systemPackages = [ pkgs.sbctl ];
}
