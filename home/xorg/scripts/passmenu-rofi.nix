# NOTE: not a module
{
  pkgs,
  lib,
}: let
  inherit (lib) makeBinPath;
  inherit (pkgs.writers) writePython3Bin;
in
  writePython3Bin "passmenu-rofi" {
    libraries = with pkgs.python3Packages; [
      click
    ];

    makeWrapperArgs = [
      "--prefix"
      "PATH"
      ":"
      (makeBinPath (with pkgs; [
        pass
        rofi
        xdotool
      ]))
    ];
  }
  ./passmenu-rofi.py
