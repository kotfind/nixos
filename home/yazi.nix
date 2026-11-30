{...}: {
  programs.yazi = {
    enable = true;
    shellWrapperName = "y";
    settings = {
      opener.vlc = [
        {
          run = ''vlc --no-one-instance --no-one-instance-when-started-from-file "$@"'';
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
