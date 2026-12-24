{
  pkgs,
  lib,
  config,
  inputs,
  system,
  ...
}: let
  inherit (pkgs) writeShellScript;
  inherit (pkgs.writers) writePython3Bin;
  inherit (lib) getExe getExe' concatStringsSep escapeShellArg optionals;
  inherit (config.hostlib) trueFor users hosts;

  # -------------------- Bin --------------------

  xrandrBin = getExe pkgs.xrandr;
  awkBin = getExe pkgs.gawk;
  bspcBin = getExe' pkgs.bspwm "bspc";
  pavucontrolBin = getExe pkgs.pavucontrol;
  alacrittyBin = getExe inputs.alacritty-fcitx-patch.packages.${system}.alacritty;
  htopBin = getExe pkgs.htop;
  playerctlBin = getExe pkgs.playerctl;
  curlBin = getExe pkgs.curl;
  jqBin = getExe pkgs.jq;
  firefoxBin = getExe pkgs.firefox;

  diskUsage =
    writePython3Bin "polybar-disk-usage" {
      libraries = with pkgs.python3Packages; [
        click
        psutil
      ];
    }
    ./scripts/disk-usage.py;

  sshCountClient =
    writePython3Bin "polybar-ssh-count-client" {
      libraries = with pkgs.python3Packages; [
        click
        pyzmq
      ];
    }
    ./scripts/ssh-count-client.py;

  htopByMemBin = writeShellScript "htop-by-mem" ''
    ${alacrittyBin} -e ${htopBin} -s PERCENT_MEM
  '';

  htopByCpuBin = writeShellScript "htop-by-cpu" ''
    ${alacrittyBin} -e ${htopBin} -s PERCENT_CPU
  '';

  # -------------------- Colors --------------------

  fg = "#ffffff";
  bg = "#000000";

  pale = "#dddddd";
  warn = "#ffff00";
  crit = "#ff0000";

  # -------------------- Fmt --------------------

  setfg = fg: txt: "%{F${fg}}${txt}%{F-}";

  act = btn: cmd: txt: "%{A${btn}:${cmd}:}${txt}%{A}";

  clamp = min: max: end: token: "%${token}:${toString min}:${toString max}:${end}%";

  btn = {
    l = "1"; # left click
    r = "3"; # right click
  };
in {
  services.polybar = {
    enable = trueFor users.kotfind;

    package = pkgs.polybar.override {
      pulseSupport = true;
    };

    script = ''
      set -euo pipefail

      until ${bspcBin} query -M >/dev/null 2>&1; do
        sleep 0.1
      done

      readarray -t monitors \
        < <(${xrandrBin} --listactivemonitors | ${awkBin} 'NR>1 { print $4; }')

      for monitor in "''${monitors[@]}"
      do
        MONITOR="$monitor" polybar master &
      done
    '';

    settings = {
      # -------------------- General --------------------

      settings = {
        format-underline = fg;
      };

      # -------------------- Bar --------------------

      "bar/master" = {
        monitor = "\${env:MONITOR}";

        width = "100%";
        height = 23;

        foreground = fg;
        background = bg;

        margin-bottom = 1;
        module-margin = 1;

        underline-size = 1;
        overline-size = 1;

        font-0 = "FiraCode Nerd Font:size=12;2";

        wm-restack = "ewmh";
      };

      # -------------------- Left --------------------

      "bar/master".modules-left = "bspwm";

      "module/bspwm" = {
        type = "internal/bspwm";

        occupied-scroll = true;

        format = "<label-state>";
        format-underline = bg;

        label-focused = "%name%";
        label-focused-padding = 1;
        label-focused-foreground = bg;
        label-focused-background = fg;

        label-occupied = "%name%";
        label-occupied-padding = 1;
        label-occupied-underline = fg;

        label-empty = "%name%";
        label-empty-padding = 1;

        label-urgent = "%name%";
        label-urgent-padding = 1;
      };

      # -------------------- Center --------------------

      "bar/master".modules-center = "";

      # -------------------- Right --------------------

      "bar/master".modules-right = concatStringsSep " " (
        [
          "time"
        ]
        ++ optionals (trueFor hosts.laptop) [
          "battery"
          "brightness"
        ]
        ++ optionals (trueFor hosts.pc) [
          "ssh"
        ]
        ++ [
          "deepseek"
          "music"
          "volume"
          "cpu"
          "memory"
          # temporarily disabled:
          # "disk"
          "tray"
        ]
      );

      "module/time" = {
        type = "internal/date";

        label = " %date%%time%";

        date = "%Y-%m-%d ";
        time = "%H:%M:%S";

        date-alt = "";
        time-alt = "%s";
      };

      "module/battery" = {
        type = "internal/battery";

        battery = "BAT0";
        adapter = "AC0";

        poll-interval = 1;

        format-charging = "<label-charging>";
        format-discharging = "<label-discharging>";

        label-full = "󱈑 %percentage%%";
        label-charging = "󰂄 %percentage%%";
        label-discharging = "󰁹 %percentage%%";
        label-low = "󰂃 %percentage%%";
      };

      "module/brightness" = {
        type = "internal/backlight";

        card = "intel_backlight";

        enable-scroll = true;

        format = "<label>";

        label = " %percentage%%";
      };

      "module/ssh" = let
        icon = "󰄙";
      in {
        type = "custom/script";

        format = "<label>";
        label = "%output%";

        tail = true;

        exec = concatStringsSep " " [
          (getExe sshCountClient)
          "--icon ${escapeShellArg icon}"
          "--crit ${escapeShellArg crit}"
          "--warn ${escapeShellArg warn}"
          "--socket /run/ssh-count/socket"
          "--timeout 3"
        ];
      };

      "module/deepseek" = let
        icon = "";
      in {
        type = "custom/script";

        format = "<label>";
        format-fail = "<label-fail>";

        interval = 60;

        exec = writeShellScript "polybar-deepseek-balance" ''
          set -euo pipefail

          cache="$HOME/.cache/deepseek-balance"
          key="$(< ${config.sops.secrets.deepseekKey.path})"

          if response="$(${curlBin} --silent --fail --max-time 10 \
            -H "Authorization: Bearer $key" \
            https://api.deepseek.com/user/balance)" \
            && balance="$(${jqBin} -r '.balance_infos[] | select(.currency == "USD") | .total_balance' <<< "$response")"
          then
            echo "$balance" > "$cache"

            dollars="''${balance%%.*}"

            if [ "$dollars" -lt 1 ]
            then
              color="${crit}"
            elif [ "$dollars" -lt 5 ]
            then
              color="${warn}"
            else
              color="${fg}"
            fi
          else
            balance="$(< "$cache")"
            color="${pale}"
          fi

          echo "%{F$color}${icon} $balance%{F-}"
        '';

        click-left = "${firefoxBin} https://platform.deepseek.com/usage";
        label = "%output%";
        label-fail = icon;
        label-fail-foreground = crit;
      };

      "module/music" = rec {
        type = "custom/script";

        format = "<label>";
        format-fail = "<label-fail>";

        interval = 1;
        exec = writeShellScript "polybar-playerctl-info" ''
          if ! status="$(${playerctlBin} status 2>/dev/null)"
          then
            echo -n '󰓛'
            exit 1
          fi

          if [ "$status" == 'Playing' ]
          then
            echo -n '󰏤'
            exit 0
          else
            echo -n '󰐊'
            exit 1
          fi
        '';

        label = let
          play = "%output%" |> act btn.l "${playerctlBin} play-pause";
          prev = "󰒮" |> act btn.l "${playerctlBin} previous";
          next = "󰒭" |> act btn.l "${playerctlBin} next";
        in "${prev} ${play} ${next}";

        label-fail = label;
        label-fail-foreground = pale;
      };

      "module/volume" = {
        type = "internal/pulseaudio";

        format-volume = "<label-volume>";
        format-muted = "<label-muted>";

        label-volume = "󰕾%percentage:3:3%%";

        label-muted = "󰖁%percentage:3:3%%";
        label-muted-foreground = pale;
        label-muted-underline = pale;

        click-right = pavucontrolBin;

        interval = 1;
      };

      "module/cpu" = rec {
        type = "internal/cpu";

        format = "<label>" |> act btn.r htopByCpuBin;
        format-warn = "<label-warn>" |> act btn.r htopByCpuBin;

        label = "%percentage:3:3%%";

        label-warn = label;
        label-warn-foreground = crit;
        label-warn-underline = crit;

        click-right = ''${alacrittyBin} -e '${htopBin} -s "PERCENT_CPU"' '';
      };

      "module/memory" = {
        type = "custom/script";

        interval = 3;

        format = "<label>" |> act btn.r htopByMemBin;
        label = "%output%";

        exec = writeShellScript "polybar-memory" ''
          set -euo pipefail

          warn="%{F${crit}}%{U${crit}}%{+u}"

          read -r mem_total mem_avail swap_total swap_free < <(
            ${awkBin} '/^MemTotal:/ { mt=$2 }
              /^MemAvailable:/ { ma=$2 }
              /^SwapTotal:/ { st=$2 }
              /^SwapFree:/ { sf=$2 }
              END { print mt, ma, st, sf }' /proc/meminfo
          )

          mem_pct=$(( (mem_total - mem_avail) * 100 / mem_total ))

          if [ "$swap_total" -gt 0 ]; then
            swap_pct=$(( (swap_total - swap_free) * 100 / swap_total ))
            printf -v body '%3d%% 󱛟%3d%%' "$mem_pct" "$swap_pct"
          else
            printf -v body '%3d%%' "$mem_pct"
          fi

          if [ "$mem_pct" -ge 80 ]; then
            printf '%s%s%%{-u}%%{F-}\n' "$warn" "$body"
          else
            printf '%s\n' "$body"
          fi
        '';
      };

      "module/disk" = let
        icon = "";
      in {
        type = "custom/script";

        interval = 3;

        format = "<label>";
        label = "%output%";

        exec = concatStringsSep " " [
          (getExe diskUsage)
          "--icon ${escapeShellArg icon}"
          "--warn-color ${escapeShellArg warn}"
          "--crit-color ${escapeShellArg crit}"
        ];
      };

      "module/tray" = {
        type = "internal/tray";

        format = "󱊖 <tray>";

        tray-spacing = 2;
        tray-size = 20;
      };
    };
  };
}
