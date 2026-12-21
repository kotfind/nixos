{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (config.hostlib) hosts mkFor;
  inherit (lib) concatMap concatStringsSep getExe;
  inherit (pkgs.writers) writePython3Bin;

  daemon =
    writePython3Bin "ssh-count-daemon" {
      libraries = with pkgs.python3Packages; [
        click
        psutil
        pyzmq
      ];
    }
    ./scripts/ssh-count-daemon.py;
in {
  services.openssh = {
    enable = true;
    settings = {
      X11Forwarding = true;
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      AllowUsers = ["kotfind"];
    };
  };

  programs = {
    mosh = {
      enable = true;
    };

    ssh = {
      setXAuthLocation = true;
      forwardX11 = true;
    };
  };

  systemd.services.ssh-count = mkFor hosts.pc {
    description = "Broadcast SSH connection counts over a Unix socket";

    wantedBy = ["multi-user.target"];
    after = ["sshd.service"];

    serviceConfig = {
      ExecStart = concatStringsSep " " (
        [
          (getExe daemon)
          "--socket /run/ssh-count/socket"
          "--interval 1"
        ]
        ++ concatMap (port: ["--port" (toString port)]) config.services.openssh.ports
      );
      Restart = "always";
      RestartSec = 1;
      RuntimeDirectory = "ssh-count";
      PrivateTmp = true;
      ProtectHome = true;
      ProtectSystem = "full";
      RestrictAddressFamilies = ["AF_UNIX"];
    };
  };
}
