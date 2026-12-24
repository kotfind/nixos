{...}: {
  programs.yazi = {
    enable = true;
    shellWrapperName = "y";
    keymap.mgr.prepend_keymap = [
      {
        on = "F";
        run = "filter_do ^(?:.{0,4}|.*[^.]....|.*.[^p]...|.*..[^a]..|.*...[^r].|.*....[^t])$";
        desc = "Hide .part files";
      }
    ];
    settings = {
      opener.vlc = [
        {
          run = "vlc --no-one-instance --no-one-instance-when-started-from-file %s";
          orphan = true;
        }
      ];
      open.rules = [
        {
          mime = "video/*";
          use = "vlc";
        }
      ];
    };
  };
}
