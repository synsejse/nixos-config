"""Update all NixOS inputs and custom sources, then verify the full system builds."""

import argparse
import base64
import io
import json
import os
from pathlib import Path
import re
import shlex
import subprocess
import tarfile
import urllib.error
import urllib.request

CACHYOS_REPO = "https://mirror.cachyos.org/repo/x86_64/cachyos"


def update_release_inputs(repo: Path) -> None:
    flake = repo / "flake.nix"
    original = text = flake.read_text()
    for name, upstream in (("mocktail", "komaruworld/mocktail"),):
        headers = {"Accept": "application/vnd.github+json", "User-Agent": "nixos-update"}
        if token := os.environ.get("GITHUB_TOKEN"):
            headers["Authorization"] = f"Bearer {token}"
        request = urllib.request.Request(
            f"https://api.github.com/repos/{upstream}/releases/latest", headers=headers
        )
        with urllib.request.urlopen(request, timeout=30) as response:
            release = json.load(response)
        tag = release.get("tag_name", "")
        if release.get("draft") or release.get("prerelease") or not re.fullmatch(
            r"v?\d+(?:\.\d+)+", tag
        ):
            raise ValueError(f"Unexpected stable release tag for {upstream}: {tag!r}")
        text, count = re.subn(
            rf'"github:{re.escape(upstream)}/[^"\n]+"',
            f'"github:{upstream}/{tag}"',
            text,
        )
        if count != 1:
            raise ValueError(f"Expected exactly one {name} input URL in flake.nix")
        print(f"Latest {name} release: {tag}", flush=True)
    if text != original:
        flake.write_text(text)


def update_cachyos_eac_kernel(repo: Path) -> None:
    """Pin pkgs/linux-cachyos-eac to the kernel CachyOS currently publishes.

    The version and checksums come from the repository's package database.
    Nix checks the downloads against them, and the package's own build check
    then requires the kernel image to be signed under the pinned CachyOS EAC
    CA, so a kernel this machine's firmware would refuse never gets built in.
    """
    request = urllib.request.Request(
        f"{CACHYOS_REPO}/cachyos.db", headers={"User-Agent": "nixos-update"}
    )
    with urllib.request.urlopen(request, timeout=60) as response:
        database = io.BytesIO(response.read())

    found: dict[str, tuple[str, str]] = {}
    with tarfile.open(fileobj=database) as archive:
        for member in archive:
            if not member.name.endswith("/desc"):
                continue
            fields: dict[str, str] = {}
            for block in archive.extractfile(member).read().decode().split("\n\n"):
                lines = block.strip().split("\n")
                if len(lines) >= 2 and lines[0].startswith("%"):
                    fields[lines[0].strip("%")] = lines[1]
            if fields.get("NAME") in ("linux-cachyos-eac", "linux-cachyos-eac-headers"):
                found[fields["NAME"]] = (fields["VERSION"], fields["SHA256SUM"])

    if len(found) != 2:
        raise ValueError("linux-cachyos-eac or its headers are missing from the CachyOS repository")
    full_version, kernel_sha256 = found["linux-cachyos-eac"]
    headers_version, headers_sha256 = found["linux-cachyos-eac-headers"]
    if headers_version != full_version:
        raise ValueError(
            f"CachyOS EAC kernel {full_version} and headers {headers_version} differ; try again later"
        )
    match = re.fullmatch(r"(\d+(?:\.\d+)+)-(\d+)", full_version)
    if not match:
        raise ValueError(f"Unexpected CachyOS EAC kernel version: {full_version!r}")
    version, pkgrel = match.groups()

    def sri(sha256: str) -> str:
        return "sha256-" + base64.b64encode(bytes.fromhex(sha256)).decode()

    package = repo / "pkgs/linux-cachyos-eac/default.nix"
    original = text = package.read_text()
    for pattern, replacement in (
        (r'(\n  version = ")[^"]+(";)', version),
        (r'(\n  pkgrel = ")[^"]+(";)', pkgrel),
        (
            r'(cachyosPackage "linux-cachyos-eac-\$\{version\}-\$\{pkgrel\}-x86_64\.pkg\.tar\.zst";\n    hash = ")[^"]+(";)',
            sri(kernel_sha256),
        ),
        (
            r'(cachyosPackage "linux-cachyos-eac-headers-\$\{version\}-\$\{pkgrel\}-x86_64\.pkg\.tar\.zst";\n    hash = ")[^"]+(";)',
            sri(headers_sha256),
        ),
    ):
        text, count = re.subn(pattern, lambda m: m.group(1) + replacement + m.group(2), text)
        if count != 1:
            raise ValueError(f"Could not update {package}: no single match for {pattern}")
    print(f"Latest CachyOS EAC kernel: {full_version}", flush=True)
    if text != original:
        package.write_text(text)


def main() -> None:
    parser = argparse.ArgumentParser(prog="update-system", description=__doc__)
    parser.add_argument("config", nargs="?", default="/etc/nixos", help="config directory")
    repo = Path(parser.parse_args().config).resolve()
    for relative in (
        "flake.nix",
        "pkgs/t3code/default.nix",
        "pkgs/mocktail-vr/default.nix",
        "pkgs/pangolin-client/default.nix",
        "pkgs/linux-cachyos-eac/default.nix",
    ):
        if not (repo / relative).is_file():
            parser.error(f"Missing {relative} in {repo}")

    def run(*args: str) -> None:
        print(f"$ {shlex.join(args)}", flush=True)
        subprocess.run(args, cwd=repo, check=True)

    try:
        update_release_inputs(repo)
        update_cachyos_eac_kernel(repo)
        run("nix", "flake", "update")
        run(
            "nix-update", "--file", "update-packages.nix", "--version=unstable",
            "--version-regex", "v(.*-nightly[.].*)",
            "--use-github-releases", "--github-releases-limit", "100",
            "--override-filename", "pkgs/t3code/default.nix", "t3code",
        )
        run(
            "nix-update", "--file", "update-packages.nix",
            "--version-regex", "linux-(.*)",
            "--use-github-releases", "--github-releases-limit", "100",
            "--override-filename", "pkgs/pangolin-client/default.nix", "pangolin-client",
        )
        run(
            "nix-update", "--file", "update-packages.nix", "--version=branch=vr",
            "--override-filename", "pkgs/mocktail-vr/default.nix", "mocktail-vr",
        )
        run("nix", "build", "--no-link", ".#nixosConfigurations.nixos.config.system.build.toplevel")
    except (
        OSError,
        ValueError,
        tarfile.TarError,
        urllib.error.URLError,
        subprocess.CalledProcessError,
    ) as error:
        parser.exit(1, f"Update failed; the running system is unchanged: {error}\n")

    print("\nAll sources are current and the system builds successfully.")
    print(f"Review: git -C {shlex.quote(str(repo))} diff")
    print(f"Activate: sudo nixos-rebuild switch --flake {shlex.quote(str(repo) + '#nixos')}")
    print("Restart updated applications after activation; reboot for kernel/desktop updates.")


if __name__ == "__main__":
    main()
