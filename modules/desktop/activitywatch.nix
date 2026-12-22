{ lib, pkgs, ... }:

let
  # Apply the same privacy filter to the service and manual invocations.
  configFile = pkgs.writeText "awatcher.toml" ''
    [[awatcher.filters]]
    match-app-id = "(?s:.*)"
    replace-title = ""
  '';
  awatcher = pkgs.writeShellScriptBin "awatcher" ''
    exec ${pkgs.awatcher}/bin/awatcher --config ${configFile} "$@"
  '';

  categories = pkgs.writeText "activitywatch-categories.json" (
    builtins.toJSON (import ./activitywatch-categories.nix { inherit lib; })
  );
  # The server stores dashboard settings in SQLite. Only initialize a new profile.
  initCategories = pkgs.writeShellScript "activitywatch-init-categories" ''
    set -eu
    url=http://127.0.0.1:5600/api/0/settings/classes
    current=$(${pkgs.curl}/bin/curl -fsS --noproxy '*' --retry 4 --retry-connrefused "$url")
    if [ "$current" = null ]; then
      ${pkgs.curl}/bin/curl -fsS --noproxy '*' --json @${categories} "$url"
    fi
  '';
in
{
  users.users.synse.packages = [
    pkgs.aw-server-rust
    awatcher
  ];

  systemd.user.services.aw-server = {
    description = "ActivityWatch server (Rust)";
    wantedBy = [ "graphical-session.target" ];
    partOf = [ "graphical-session.target" ];
    after = [ "graphical-session.target" ];
    serviceConfig = {
      ExecStart = "${pkgs.aw-server-rust}/bin/aw-server";
      ExecStartPost = "-${initCategories}";
      Restart = "on-failure";
      RestartSec = 3;
    };
  };

  systemd.user.services.awatcher = {
    description = "ActivityWatch window and idle watcher for Wayland/KWin";
    wantedBy = [ "graphical-session.target" ];
    partOf = [ "graphical-session.target" ];
    requires = [ "aw-server.service" ];
    after = [
      "graphical-session.target"
      "plasma-workspace.target"
      "aw-server.service"
    ];
    serviceConfig = {
      ExecStart = "${awatcher}/bin/awatcher";
      Restart = "on-failure";
      RestartSec = 3;
    };
  };
}
