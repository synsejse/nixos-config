# Local packages

Each package has its own directory, with `default.nix` and any patches, launchers,
desktop entries, or bundled sources beside it. `../overlays/default.nix` exposes
the packages; `../modules/apps.nix` selects desktop applications for this host.

- `cachyos-eac-boot`: CachyOS's signed systemd-boot and the CachyOS EAC CA
  certificate, unmodified. `../modules/eac.nix` installs the loader on the ESP.
  The build fails unless the certificate is the one enrolled in this machine's
  firmware and the loader is signed under it.
- `discord-phoenix`: Discord's native client from its stable channel, unmodified,
  in an FHS environment. Discord expires each build 14 days after making it, so
  update at least that often. Trimmed from nixpkgs PR #600743; use the nixpkgs
  package once that is merged.
- `linux-cachyos-eac`: CachyOS's prebuilt Easy Anti-Cheat kernel and modules,
  repackaged byte for byte so their signatures stay valid. It is the system
  kernel. The build fails unless the image is signed under the CachyOS EAC CA.
- `linux-cachyos-eac-nvidia-open`: NVIDIA's open kernel modules from the same
  CachyOS release, as that kernel only loads modules signed with its own key.
  Their version has to be that of the driver in nixpkgs, or evaluation fails.
- `mocktail`: upstream's package from the pinned release tag, wrapped so the
  runtime and its helpers find their graphics libraries and each other.
- `mocktail-vr`: pinned upstream VR source, pinned vendored dependencies, the
  headset-independent readiness patch, and the WiVRn launcher. User configuration,
  login data, and payloads remain in the existing XDG `mocktail-vr` directories.
- `pangolin-client`: official Pangolin Linux desktop client and background
  tunnel daemon (`.deb` release), wrapped for GTK/WebKitGTK and paired with
  `pangolin-cli` and the `pangolin-client` systemd service in
  `../modules/core/networking.nix`.
- `saidler-vpn`: FortiGate-patched vpnc and a launcher that reads the email code
  over IMAP. Passwords and mail settings stay in `~/.config/saidler-vpn/`.
- `t3code`: T3 Code nightly, with the Wayland launcher and Android device tools.

These applications are retained by the NixOS system profile. They do not depend on
home-directory `result` links, saved development shells, or local build folders.

## Updating everything

Run from any directory, without sudo:

```sh
nix run /etc/nixos#update
```

The updater checks all flake inputs and the pins for Mocktail, CachyOS's signed
boot loader, the CachyOS EAC kernel with its NVIDIA modules, Discord Phoenix,
T3 Code nightly, Pangolin Client, and Mocktail VR in a temporary copy.
It lists each proposed update with its current and new version or revision.
It also compares this host's system-wide packages and per-user packages
declared in NixOS under the current and proposed pins. The table shows version
changes, additions, removals, and same-version rebuilds.
Enter `y` to apply the displayed changes and build the full NixOS system.
Press Enter to cancel. When all sources are current, the command exits
without building. Mocktail VR's submodules follow its selected revision.

The command edits `flake.nix`, `flake.lock`, and the custom package definitions as
needed. After a successful build, a second prompt lists the changed files and
the destination branch. Enter `y` to commit those files and push, or press
Enter to keep the edits local. Other staged files stay staged. If an updated
file already had local edits, review and commit it manually.

After a successful build, activate through your usual NixOS rebuild:

```sh
sudo nixos-rebuild switch --flake /etc/nixos#nixos
```

Restart updated applications after activation; reboot for kernel and desktop
updates. With a config clone elsewhere, pass its path:

```sh
nix run /path/to/nixos-config#update -- /path/to/nixos-config
```

If an update or build fails, inspect `git diff` and
resolve the failure before rebuilding. Build failures leave the current system
generation running.
