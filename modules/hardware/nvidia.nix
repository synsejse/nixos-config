# GeForce RTX 5080. Replaces ./amd.nix.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  modules = pkgs.linux-cachyos-eac-nvidia-open;
  driver = config.boot.kernelPackages.nvidiaPackages.production;
in
{
  assertions = [
    {
      assertion = driver.version == modules.version;
      message = ''
        nixpkgs has NVIDIA's driver ${driver.version}, but CachyOS built its
        kernel modules from ${modules.version}. Both have to match: keep the
        older of the two until the other one has caught up.
      '';
    }
  ];

  services.xserver.videoDrivers = [ "nvidia" ];
  services.lact.enable = true;

  nixpkgs.overlays = [
    (_final: prev: {
      # btop only finds the driver's libnvidia-ml (GPU stats) with CUDA support.
      btop = prev.btop.override { cudaSupport = true; };
    })
  ];

  # Expose AMD CPU energy counters to monitors.
  services.udev.extraRules = ''
    ACTION=="add|change", SUBSYSTEM=="powercap", KERNEL=="intel-rapl:*", TEST=="energy_uj", RUN+="${pkgs.coreutils}/bin/chmod a+r /sys%p/energy_uj"
  '';

  # NixOS only loads these at the start if the X server is enabled, and Plasma
  # runs on Wayland here.
  boot.kernelModules = [
    "nvidia"
    "nvidia_modeset"
    "nvidia_drm"
  ];

  hardware.nvidia = {
    # The RTX 50 series only works with the open kernel modules.
    open = true;
    # The libraries come from nixpkgs, the modules from CachyOS (../eac.nix).
    package = driver.overrideAttrs (old: {
      passthru = old.passthru // {
        open = modules;
      };
    });
  };
}
