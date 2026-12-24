{
  pkgs,
  config,
  ...
}: let
  inherit (config.hostlib) users mkFor;

  # fix Tcl/Tk 9 incompatibility: legacy trace API was removed
  plakativ = pkgs.plakativ.overridePythonAttrs (old: {
    postPatch =
      (old.postPatch or "")
      + ''
        substituteInPlace plakativ.py --replace-fail '.trace("w", callback)' '.trace_add("write", callback)' --replace-fail 'assert op == "w"' 'assert op == "write"'
      '';
  });
in {
  home.packages = mkFor users.kotfind [plakativ];
}
