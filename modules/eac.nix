# Easy Anti-Cheat Linux v2 (Fortnite) on NixOS.
#
# EAC only starts a protected game when the boot chain was verified by keys
# Epic recognises, and the kernel enforces lockdown and signed modules. A
# kernel built here, or anything signed with this machine's own Secure Boot
# key, can never qualify. So the system runs CachyOS's prebuilt, CachyOS-signed
# kernel (see ../pkgs/linux-cachyos-eac) and is started by CachyOS's signed
# systemd-boot, so that nothing in the chain is signed locally:
#
#   firmware -> CachyOS-signed systemd-boot -> CachyOS-signed kernel -> NixOS
#
# NixOS's systemd-boot module writes the menu entries and copies each
# generation's kernel to the ESP unchanged, which keeps its signature valid.
#
# Secure Boot stays on. The firmware keys are this machine's own, managed with
# sbctl in /var/lib/sbctl; the CachyOS EAC CA was added to the Secure Boot db:
#   sudo install -Dm644 ${pkgs.cachyos-eac-boot}/cachyos-eac-ca.der \
#     /var/lib/sbctl/keys/custom/db/cachyos-eac-ca.der
#   sudo sbctl enroll-keys --append --partial db --custom --ignore-immutable
{
  config,
  lib,
  pkgs,
  ...
}:

let
  esp = config.boot.loader.efi.efiSysMountPoint;
in
{
  # Kernel arguments from Easy Anti-Cheat's Linux setup guide.
  boot.kernelParams = [
    "lockdown=integrity"
    "module.sig_enforce=1"
    "sysctl.kernel.kexec_load_disabled=1"
    "iommu.passthrough=0"
    "intel_iommu=on"
  ];
  security.lsm = lib.mkForce [
    "landlock"
    "lockdown"
    "yama"
    "integrity"
    "bpf"
  ];

  # This kernel only loads modules CachyOS signed at build time, so nothing
  # built out of tree can be used, including the driver in ./hardware/openrazer.
  boot.extraModulePackages = lib.mkForce [ ];
  hardware.openrazer.enable = lib.mkForce false;

  # bootctl installs the systemd-boot that Nix built, which is unsigned and
  # which the firmware would refuse. Put CachyOS's signed build in its place
  # after every boot loader installation, including at the fallback path the
  # firmware uses when its own boot entries are lost.
  boot.loader.systemd-boot.extraInstallCommands = ''
    for loader in EFI/systemd/systemd-bootx64.efi EFI/BOOT/BOOTX64.EFI; do
      ${pkgs.coreutils}/bin/install -m644 \
        ${pkgs.cachyos-eac-boot}/systemd-bootx64.efi "${esp}/$loader"
    done
  '';

  # Epic's launcher installs the anti-cheat service itself (as root, through
  # pkexec) into these FHS locations, which systemd on NixOS does read. They
  # only need to exist. The installer also calls `systemctl` by name, and
  # pkexec's fixed search path has no NixOS directory in it.
  systemd.tmpfiles.rules = [
    "d /usr/local/bin 0755 root root -"
    "d /usr/lib/systemd/system 0755 root root -"
    "d /usr/lib/systemd/system/sockets.target.d 0755 root root -"
    "L+ /usr/bin/systemctl - - - - /run/current-system/sw/bin/systemctl"
  ];
}
