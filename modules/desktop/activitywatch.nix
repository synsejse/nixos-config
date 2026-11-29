{ pkgs, ... }:

{
  users.users.synse.packages = with pkgs; [
    aw-server-rust
    awatcher
  ];

  systemd.user.services.aw-server = {
    description = "ActivityWatch server (Rust)";
    wantedBy = [ "graphical-session.target" ];
    partOf = [ "graphical-session.target" ];
    after = [ "graphical-session.target" ];
    serviceConfig = {
      ExecStart = "${pkgs.aw-server-rust}/bin/aw-server";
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
      ExecStart = "${pkgs.awatcher}/bin/awatcher";
      Restart = "on-failure";
      RestartSec = 3;
    };
  };
}
