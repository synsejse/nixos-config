# Local packages. Feature-specific overrides live with their modules.
{ inputs, ... }:

{
  nixpkgs.overlays = [
    (final: prev: {
      mocktail = final.callPackage ../pkgs/mocktail {
        mocktailSource = inputs.mocktail;
      };
      mocktail-vr = final.callPackage ../pkgs/mocktail-vr { };
      android-device-sdk = final.callPackage ../pkgs/android-device-sdk { };
      t3code = final.callPackage ../pkgs/t3code { };
      pangolin-client = final.callPackage ../pkgs/pangolin-client { };
      saidler-vpn = final.callPackage ../pkgs/saidler-vpn { };
      linux-cachyos-eac = final.callPackage ../pkgs/linux-cachyos-eac { };
      linuxPackages_cachyos-eac = final.linuxPackagesFor final.linux-cachyos-eac;
      cachyos-eac-boot = final.callPackage ../pkgs/cachyos-eac-boot { };
      linuxblaster-control = final.callPackage "${inputs.linuxblaster-control}/nix/package.nix" { };
      razerr-rs = (final.callPackage "${inputs.razerr-rs}/nix/package.nix" { }).overrideAttrs (old: {
        # The Rust setup hook now requires the system AWS-LC library.
        buildInputs = (old.buildInputs or [ ]) ++ [ final.aws-lc ];
      });
    })
  ];
}
