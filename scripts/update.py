"""Preview updates to NixOS inputs and custom sources, then confirm and build."""

import argparse
import base64
import io
import json
import os
from pathlib import Path
import re
import shlex
import shutil
import subprocess
import sys
import tarfile
import tempfile
import urllib.error
import urllib.request

CACHYOS_REPO = "https://mirror.cachyos.org/repo/x86_64/cachyos"
DISCORD_MANIFEST = (
    "https://updates.discord.com/distributions/phoenix/manifests/latest"
    "?channel=stable&platform=linux&arch=x64"
)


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
    if text != original:
        flake.write_text(text)


def cachyos_packages(*names: str) -> dict[str, tuple[str, str, str]]:
    """Read the version, checksum and description of packages from CachyOS's package database."""
    request = urllib.request.Request(
        f"{CACHYOS_REPO}/cachyos.db", headers={"User-Agent": "nixos-update"}
    )
    with urllib.request.urlopen(request, timeout=60) as response:
        database = io.BytesIO(response.read())

    found: dict[str, tuple[str, str, str]] = {}
    with tarfile.open(fileobj=database) as archive:
        for member in archive:
            if not member.name.endswith("/desc"):
                continue
            fields: dict[str, str] = {}
            for block in archive.extractfile(member).read().decode().split("\n\n"):
                lines = block.strip().split("\n")
                if len(lines) >= 2 and lines[0].startswith("%"):
                    fields[lines[0].strip("%")] = lines[1]
            if fields.get("NAME") in names:
                found[fields["NAME"]] = (fields["VERSION"], fields["SHA256SUM"], fields["DESC"])

    if missing := [name for name in names if name not in found]:
        raise ValueError(f"Missing from the CachyOS repository: {', '.join(missing)}")
    return found


def sri(sha256: str) -> str:
    return "sha256-" + base64.b64encode(bytes.fromhex(sha256)).decode()


def update_cachyos_eac_boot(repo: Path) -> None:
    """Pin CachyOS's signed systemd-boot and its EAC CA certificate to the current releases.

    The package's own build check requires the certificate to be the one
    enrolled in this machine's firmware and the loader to be signed under it,
    so a loader the firmware would refuse never gets installed.
    """
    found = cachyos_packages("systemd-boot-cachyos-signed", "cachyos-eac-signing-key")
    loader_version, loader_sha256, _ = found["systemd-boot-cachyos-signed"]
    key_version, key_sha256, _ = found["cachyos-eac-signing-key"]
    if not re.fullmatch(r"\d+(?:\.\d+)*_\d+-\d+", loader_version):
        raise ValueError(f"Unexpected CachyOS systemd-boot version: {loader_version!r}")
    if not re.fullmatch(r"\d+(?:\.\d+)*-\d+", key_version):
        raise ValueError(f"Unexpected CachyOS EAC signing key version: {key_version!r}")

    package = repo / "pkgs/cachyos-eac-boot/default.nix"
    original = text = package.read_text()
    for pattern, replacement in (
        (r'(\n  version = ")[^"]+(";)', loader_version),
        (r'(\n  signingKeyVersion = ")[^"]+(";)', key_version),
        (
            r'(cachyosPackage "systemd-boot-cachyos-signed-\$\{version\}-x86_64\.pkg\.tar\.zst";\n      hash = ")[^"]+(";)',
            sri(loader_sha256),
        ),
        (
            r'(cachyosPackage "cachyos-eac-signing-key-\$\{signingKeyVersion\}-any\.pkg\.tar\.zst";\n      hash = ")[^"]+(";)',
            sri(key_sha256),
        ),
    ):
        text, count = re.subn(pattern, lambda m: m.group(1) + replacement + m.group(2), text)
        if count != 1:
            raise ValueError(f"Could not update {package}: no single match for {pattern}")
    if text != original:
        package.write_text(text)


def update_cachyos_eac_kernel(repo: Path) -> None:
    """Pin the CachyOS EAC kernel and its NVIDIA modules to what CachyOS currently publishes.

    The version and checksums come from the repository's package database.
    Nix checks the downloads against them, and the package's own build check
    then requires the kernel image to be signed under the pinned CachyOS EAC
    CA, so a kernel this machine's firmware would refuse never gets built in.
    The NVIDIA modules only load into the kernel of their own release.
    """
    found = cachyos_packages(
        "linux-cachyos-eac", "linux-cachyos-eac-headers", "linux-cachyos-eac-nvidia-open"
    )
    full_version, kernel_sha256, _ = found["linux-cachyos-eac"]
    headers_version, headers_sha256, _ = found["linux-cachyos-eac-headers"]
    nvidia_version, nvidia_sha256, nvidia_description = found["linux-cachyos-eac-nvidia-open"]
    if not full_version == headers_version == nvidia_version:
        raise ValueError(
            f"CachyOS EAC kernel {full_version}, headers {headers_version} and NVIDIA modules"
            f" {nvidia_version} differ; try again later"
        )
    driver = re.search(r"nvidia open modules of (\d+(?:\.\d+)+) driver", nvidia_description)
    if not driver:
        raise ValueError(f"No driver version in {nvidia_description!r}")
    match = re.fullmatch(r"(\d+(?:\.\d+)+)-(\d+)", full_version)
    if not match:
        raise ValueError(f"Unexpected CachyOS EAC kernel version: {full_version!r}")
    version, pkgrel = match.groups()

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
    if text != original:
        package.write_text(text)

    package = repo / "pkgs/linux-cachyos-eac-nvidia-open/default.nix"
    original = text = package.read_text()
    for pattern, replacement in (
        (r'(\n  version = ")[^"]+(";)', driver.group(1)),
        (r'(\n    hash = ")[^"]+(";)', sri(nvidia_sha256)),
    ):
        text, count = re.subn(pattern, lambda m: m.group(1) + replacement + m.group(2), text)
        if count != 1:
            raise ValueError(f"Could not update {package}: no single match for {pattern}")
    if text != original:
        package.write_text(text)


def update_discord_phoenix(repo: Path) -> None:
    """Pin Discord Phoenix to the build Discord's stable channel currently offers."""
    request = urllib.request.Request(DISCORD_MANIFEST, headers={"User-Agent": "nixos-update"})
    with urllib.request.urlopen(request, timeout=30) as response:
        manifest = json.load(response)
    if manifest.get("required_modules"):
        raise ValueError("Discord Phoenix now needs separate modules, which the package doesn't install")
    build = manifest["full"]
    version = ".".join(str(int(part)) for part in build["host_version"])
    # Discord serves the same package from two hosts.
    path = f"discordapp.net/distro/phoenix/stable/linux/x64/{version}/full.distro"
    if build["url"] not in (f"https://stable.dl2.{path}", f"https://dl.{path}"):
        raise ValueError(f"Unexpected Discord Phoenix download URL: {build['url']!r}")
    if not re.fullmatch(r"[0-9a-f]{64}", build["package_sha256"]):
        raise ValueError(f"Unexpected Discord Phoenix checksum: {build['package_sha256']!r}")
    checksum = sri(build["package_sha256"])

    package = repo / "pkgs/discord-phoenix/default.nix"
    original = text = package.read_text()
    for pattern, replacement in (
        (r'(\n  version = ")[^"]+(";)', version),
        (r'(\n    hash = ")[^"]+(";)', checksum),
    ):
        text, count = re.subn(pattern, lambda m: m.group(1) + replacement + m.group(2), text)
        if count != 1:
            raise ValueError(f"Could not update {package}: no single match for {pattern}")
    if text != original:
        package.write_text(text)


PACKAGES = (
    "cachyos-eac-boot",
    "linux-cachyos-eac",
    "linux-cachyos-eac-nvidia-open",
    "discord-phoenix",
    "t3code",
    "pangolin-client",
    "mocktail-vr",
)
SOURCES = ("flake.nix", "flake.lock", *(f"pkgs/{name}/default.nix" for name in PACKAGES))


def copy_config(repo: Path, preview: Path) -> None:
    # Match the files Nix sees in a Git flake, including uncommitted edits.
    if subprocess.run(
        ["git", "rev-parse", "--show-toplevel"], cwd=repo, capture_output=True
    ).returncode == 0:
        files = subprocess.check_output(["git", "ls-files", "--cached", "-z"], cwd=repo)
        for filename in os.fsdecode(files).split("\0"):
            if not filename:
                continue
            src = repo / filename
            if src.is_file() or src.is_symlink():
                dest = preview / filename
                dest.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(src, dest, follow_symlinks=False)
    else:
        shutil.copytree(
            repo, preview, dirs_exist_ok=True, symlinks=True,
            ignore=shutil.ignore_patterns(".git", "result", "result-*"),
        )

    for name in SOURCES:
        path = preview / name
        if path.resolve() != path or (not path.is_file() and name != "flake.lock"):
            raise ValueError(f"Expected a regular config file at {name}")
    subprocess.run(["git", "init", "-q"], cwd=preview, check=True)
    subprocess.run(["git", "add", "-f", "."], cwd=preview, check=True)


def package_pin(source: str) -> str:
    fields = dict(re.findall(r'^\s*(version|pkgrel|rev) = "([^"]+)";', source, re.M))
    pin = fields.get("version", "local source")
    if "pkgrel" in fields:
        pin += "-" + fields["pkgrel"]
    if "rev" in fields:
        pin += "@" + fields["rev"][:12]
    return pin


def flake_pins(source: str) -> dict:
    if not source:
        return {}
    lock = json.loads(source)
    pins = {}

    def visit(node: str, prefix: str) -> None:
        for name, target in lock["nodes"][node].get("inputs", {}).items():
            path = prefix + name
            if isinstance(target, list):
                pins[path] = ("follows " + "/".join(target), target)
                continue
            entry = lock["nodes"][target]
            locked = entry["locked"]
            pin = locked.get("rev", locked.get("narHash", ""))[:12]
            ref = entry["original"].get("ref", "")
            if re.fullmatch(r"v?\d+(?:\.\d+)+", ref):
                pin = f"{ref}@{pin}"
            pins[path] = (pin or locked["type"], (locked, entry["original"]))
            visit(target, path + "/")

    visit(lock["root"], "")
    return pins


def show_plan(before: dict, after: dict) -> None:
    rows = []
    for name in PACKAGES:
        file = f"pkgs/{name}/default.nix"
        if before[file] != after[file]:
            old, new = package_pin(before[file]), package_pin(after[file])
            rows.append((name, old, new if old != new else new + " (source changed)"))

    old_inputs, new_inputs = (flake_pins(state["flake.lock"]) for state in (before, after))
    for name in sorted(old_inputs.keys() | new_inputs.keys()):
        old, new = old_inputs.get(name), new_inputs.get(name)
        if old != new:
            current = old[0] if old else "—"
            proposed = new[0] if new else "—"
            if current == proposed:
                proposed += " (metadata changed)"
            rows.append((name, current, proposed))

    if (before["flake.nix"] != after["flake.nix"]
            and old_inputs.get("mocktail") == new_inputs.get("mocktail")):
        pattern = r'"github:komaruworld/mocktail/([^"]+)"'
        old, new = (re.search(pattern, s["flake.nix"])[1] for s in (before, after))
        rows.append(("mocktail release", old, new))
    if before["flake.lock"] != after["flake.lock"] and old_inputs == new_inputs:
        rows.append(("flake.lock", "current", "refresh lock metadata"))

    print_table("Proposed source updates", "Package / flake input", rows)


def print_table(title: str, column: str, rows: list) -> None:
    print(f"\n{title} ({len(rows)})")
    if not rows:
        return
    table = [(column, "Current", "Proposed"), *rows]
    name_width, old_width = (max(len(row[i]) for row in table) for i in (0, 1))
    for name, old, new in table:
        print(f"  {name:<{name_width}}  {old:<{old_width}}  {new}")


def system_packages(root: Path) -> dict:
    expression = """config: let
      userPackages = builtins.concatMap (user: user.packages)
        (builtins.attrValues config.users.users);
    in map (p: let parsed = builtins.parseDrvName p.name; in {
      name = p.pname or parsed.name;
      version = p.version or parsed.version;
      output = p.outPath;
    }) (config.environment.systemPackages ++ userPackages)"""
    data = subprocess.check_output(
        ["nix", "eval", "--json", "--no-write-lock-file",
         ".#nixosConfigurations.nixos.config", "--apply", expression],
        cwd=root,
    )
    packages = {}
    for pkg in json.loads(data):
        packages.setdefault(pkg["name"], set()).add((pkg["version"], pkg["output"]))
    return packages


def show_system_updates(before: dict, after: dict) -> None:
    def versions(outputs: set) -> str:
        return ", ".join(sorted({version or "unversioned" for version, _ in outputs})) or "—"

    rows = []
    for name in sorted(before.keys() | after.keys()):
        old, new = before.get(name, set()), after.get(name, set())
        if old != new:
            current, proposed = versions(old), versions(new)
            if current == proposed:
                proposed += " (rebuild)"
            rows.append((name, current, proposed))
    print_table("NixOS system package changes", "Package", rows)


def confirm(prompt: str) -> bool:
    while True:
        try:
            answer = input(f"\n{prompt} [y/N] ").strip().casefold()
        except EOFError:
            print("\nInput closed before confirmation.")
            return False
        if answer in ("y", "yes"):
            return True
        if answer in ("", "n", "no"):
            return False
        print(f"Unrecognized answer {ascii(answer)}. Enter y or n.")


def git_output(repo: Path, *args: str) -> str:
    return subprocess.check_output(["git", *args], cwd=repo, text=True).strip()


def publish_context(repo: Path, paths: list[str]) -> tuple[str, str] | None:
    branch = subprocess.run(
        ["git", "symbolic-ref", "--quiet", "--short", "HEAD"], cwd=repo,
        capture_output=True, text=True,
    )
    if branch.returncode or git_output(repo, "status", "--porcelain", "--", *paths):
        return None
    head = subprocess.run(["git", "rev-parse", "--verify", "HEAD"], cwd=repo, capture_output=True)
    if head.returncode:
        return None
    return branch.stdout.strip(), head.stdout.decode().strip()


def offer_publish(repo: Path, context: tuple[str, str] | None, paths: list[str], after: dict) -> None:
    if context is None:
        print("Automatic publishing requires a checked-out branch and clean update files before applying.")
        return
    branch, head = context
    ref = f"refs/heads/{branch}"
    upstream = git_output(repo, "for-each-ref", "--format=%(upstream:remotename) %(upstream:remoteref)", ref)
    if upstream:
        remote, destination = upstream.split(" ", 1)
    else:
        remotes = git_output(repo, "remote").splitlines()
        if "origin" in remotes:
            remote = "origin"
        elif len(remotes) == 1:
            remote = remotes[0]
        else:
            print("Set a Git upstream to enable automatic publishing.")
            return
        destination = ref
    print("\nUpdated files:", *paths, sep="\n  ")
    if not confirm(f"Commit these files and push {branch} to {remote}/{destination.removeprefix('refs/heads/')}?"):
        print("Updates kept in the working tree.")
        return
    if (git_output(repo, "rev-parse", "--abbrev-ref", "HEAD") != branch
            or git_output(repo, "rev-parse", "HEAD") != head
            or any((repo / path).read_text() != after[path] for path in paths)
            or git_output(repo, "diff", "--cached", "--name-only", "--", *paths)):
        raise ValueError("The branch or updated files changed. Review the changes before committing.")
    subprocess.run(["git", "add", "--intent-to-add", "--", *paths], cwd=repo, check=True)
    subprocess.run(
        ["git", "commit", "--only", "-m", "Update NixOS inputs and packages", "--", *paths],
        cwd=repo, check=True,
    )
    commit = git_output(repo, "rev-parse", "HEAD")
    target = f"{remote}/{destination.removeprefix('refs/heads/')}"
    print(f"Pushing {commit[:12]} to {target}…", flush=True)
    try:
        push = subprocess.run(
            ["git", "push", "--", remote, f"{commit}:{destination}"],
            cwd=repo, timeout=60,
        )
    except subprocess.TimeoutExpired:
        raise ValueError(
            f"Update commit {commit[:12]} was created locally. Git push timed out after 60s."
        ) from None
    if push.returncode:
        raise ValueError(f"Update commit {commit[:12]} was created locally. Git push failed.")


def check_source(repo: Path, label: str, *args: str) -> None:
    print(f"Checking {label}…", flush=True)
    result = subprocess.run(
        args, cwd=repo, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT, text=True, errors="replace",
    )
    if result.returncode:
        print(result.stdout, file=sys.stderr, end="")
        result.check_returncode()


def update_sources(repo: Path) -> None:
    update_release_inputs(repo)
    update_cachyos_eac_boot(repo)
    update_cachyos_eac_kernel(repo)
    update_discord_phoenix(repo)
    check_source(repo, "flake inputs", "nix", "flake", "update")
    check_source(
        repo, "T3 Code nightly", "nix-update", "--file", "update-packages.nix", "--version=unstable",
        "--version-regex", "v(.*-nightly[.].*)",
        "--use-github-releases", "--github-releases-limit", "100",
        "--override-filename", "pkgs/t3code/default.nix", "t3code",
    )
    check_source(
        repo, "Pangolin Client", "nix-update", "--file", "update-packages.nix",
        "--version-regex", "linux-(.*)",
        "--use-github-releases", "--github-releases-limit", "100",
        "--override-filename", "pkgs/pangolin-client/default.nix", "pangolin-client",
    )
    check_source(
        repo, "Mocktail VR", "nix-update", "--file", "update-packages.nix", "--version=branch=vr",
        "--override-filename", "pkgs/mocktail-vr/default.nix", "mocktail-vr",
    )


def source_files(root: Path) -> dict[str, str]:
    return {name: (root / name).read_text() if (root / name).exists() else "" for name in SOURCES}


def main() -> None:
    parser = argparse.ArgumentParser(prog="update-system", description=__doc__)
    parser.add_argument("config", nargs="?", default="/etc/nixos", help="config directory")
    repo = Path(parser.parse_args().config).resolve()

    try:
        with tempfile.TemporaryDirectory(prefix="nixos-update-") as directory:
            preview = Path(directory).resolve()
            print("Checking for updates in a temporary copy…", flush=True)
            copy_config(repo, preview)
            before = source_files(preview)
            print("Reading current NixOS system packages…", flush=True)
            current_packages = system_packages(preview)
            base = subprocess.check_output(["git", "write-tree"], cwd=preview, text=True).strip()
            update_sources(preview)
            after = source_files(preview)
            if before == after:
                print("All sources are up to date.")
                return

            print("Reading proposed NixOS system packages…", flush=True)
            proposed_packages = system_packages(preview)
            show_plan(before, after)
            show_system_updates(current_packages, proposed_packages)
            if not confirm("Apply these updates and build the system?"):
                print("Update cancelled.")
                return

            if source_files(repo) != before:
                raise ValueError("Config sources changed during the preview. Run the updater again.")
            changed = [path for path in SOURCES if before[path] != after[path]]
            context = publish_context(repo, changed)
            # Include a newly generated lockfile. Apply the whole reviewed patch in one go.
            subprocess.run(["git", "add", "--", *SOURCES], cwd=preview, check=True)
            patch = subprocess.check_output(
                ["git", "diff", "--cached", "--no-ext-diff", "--no-textconv",
                 "--src-prefix=a/", "--dst-prefix=b/", base, "--", *SOURCES], cwd=preview
            )
            subprocess.run(
                ["git", f"--git-dir={preview}/.git", f"--work-tree={repo}",
                 "apply", "-p1", "--whitespace=nowarn"], cwd=repo, input=patch, check=True
            )
        print("Building the updated NixOS system…", flush=True)
        subprocess.run(
            ["nix", "build", "--no-link", ".#nixosConfigurations.nixos.config.system.build.toplevel"],
            cwd=repo, stdin=subprocess.DEVNULL, check=True,
        )
        print("System build succeeded.")
        offer_publish(repo, context, changed, after)
    except KeyboardInterrupt:
        parser.exit(130, "\nUpdate interrupted.\n")
    except (
        OSError,
        ValueError,
        tarfile.TarError,
        urllib.error.URLError,
        subprocess.CalledProcessError,
    ) as error:
        parser.exit(1, f"Update failed; the running system is unchanged: {error}\n")

    print(f"Activate: sudo nixos-rebuild switch --flake {shlex.quote(str(repo) + '#nixos')}")
    print("Restart updated applications after activation; reboot for kernel/desktop updates.")


if __name__ == "__main__":
    main()
