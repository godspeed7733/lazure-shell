{ config, lib, pkgs, ... }:
let
  cfg = config.programs.lazure-shell;
in
{
  config = lib.mkIf cfg.enable (lib.mkMerge [
  {
    systemd.user.services.lazure-backup = {
      Unit.Description = "Incremental backup (lazure-backup)";
      Service = {
        Type = "oneshot";
        ExecStart = "${config.home.profileDirectory}/bin/lazure-backup auto";
        Nice = 19;
        IOSchedulingClass = "idle";
      };
    };

    systemd.user.timers.lazure-backup = {
      Unit.Description = "Hourly Incremental backup";
      Timer = {
        OnCalendar = "hourly";
        OnStartupSec = "10min";
        Persistent = true;
        RandomizedDelaySec = "3min";
      };
      Install.WantedBy = [ "timers.target" ];
    };

    systemd.user.services.lazure-shell = {
      Unit = {
        Description = "Lazure shell (Quickshell)";
        PartOf = [ "graphical-session.target" ];
        After = [ "graphical-session.target" ];
        StartLimitIntervalSec = 0;
      };
      Service = {
        ExecStart = "${config.home.profileDirectory}/bin/qs -p %h/.config/quickshell/lazure";
        Restart = "always";
        RestartSec = 2;
        KillMode = "process";
      };
      Install.WantedBy = [ "graphical-session.target" ];
    };

    systemd.user.services.lazure-audio-reclaim = {
      Unit = {
        Description = "Reconnect Bluetooth headphones when playback starts";
        X-Restart-Triggers = [ "${../shell/lazure-audio-reclaim.py}" ];
        After = [ "pipewire-pulse.service" "wireplumber.service" ];
        PartOf = [ "graphical-session.target" ];
      };
      Service = {
        ExecStart = "${config.home.profileDirectory}/bin/lazure-audio-reclaim watch";
        Restart = "always";
        RestartSec = 5;
      };
      Install.WantedBy = [ "graphical-session.target" ];
    };

    systemd.user.services.sori = {
      Unit = {
        Description = "Sori voice assistant";
        After = [ "pipewire.service" "wireplumber.service" ];
      };
      Service = {
        ExecCondition = "${pkgs.coreutils}/bin/test -e %h/.local/state/lazure-settings/sori-on";
        ExecStart = "${config.home.profileDirectory}/bin/sori";
        Environment = [ "PATH=${config.home.profileDirectory}/bin:/run/current-system/sw/bin:/run/wrappers/bin" "PYTHONUNBUFFERED=1" ];
        Restart = "on-failure";
        RestartSec = 10;
        Nice = 5;
      };
    };

    xdg.configFile."xdg-desktop-portal-termfilechooser/config".text = ''
      [filechooser]
      cmd=${config.home.profileDirectory}/bin/lazure-picker-portal
      default_dir=$HOME
      create_help_file=0
      open_mode=last
      save_mode=suggested
    '';

    home.activation.lazureLanguage = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      f="$HOME/.local/state/lazure-settings/hypr-language.conf"
      if [ ! -e "$f" ]; then
        mkdir -p "$(dirname "$f")"
        printf 'env = LANG,en_GB.UTF-8\n' > "$f"
      fi
    '';

    home.activation.lazureIconInbox = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      mkdir -p "$HOME/.local/share/lazure-icons/import/done"
    '';

    home.activation.hicolorIndexTheme = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      if [ ! -e "$HOME/.local/share/icons/hicolor/index.theme" ] \
         && [ -e /run/current-system/sw/share/icons/hicolor/index.theme ]; then
        mkdir -p "$HOME/.local/share/icons/hicolor"
        cp /run/current-system/sw/share/icons/hicolor/index.theme \
           "$HOME/.local/share/icons/hicolor/index.theme"
      fi
    '';

    systemd.user.paths.lazure-icons-import = {
      Unit.Description = "Watch the icon import folder";
      Path = {
        PathChanged = "%h/.local/share/lazure-icons/import";
        Unit = "lazure-icons-import.service";
      };
      Install.WantedBy = [ "default.target" ];
    };

    systemd.user.services.lazure-icons-import = {
      Unit.Description = "Convert dropped icons";
      Service = {
        Type = "oneshot";
        ExecStartPre = "${pkgs.coreutils}/bin/sleep 1";
        ExecStart = "${config.home.profileDirectory}/bin/lazure-icons-import";
        Environment = "PATH=${config.home.profileDirectory}/bin:/run/current-system/sw/bin";
      };
    };
  }

  (lib.mkIf cfg.superKeys.enable {
    systemd.user.services.lazure-keys = let
      keys = lib.stringToCharacters "abcdefghijklmnopqrstuvwxyz0123456789"
        ++ [ "comma" "dot" "slash" "minus" "equal" "semicolon" "apostrophe" "leftbrace" "rightbrace" "backslash" "enter" "102nd" ];
      map' = from: to: skip: lib.listToAttrs (map (k: lib.nameValuePair "${from}${k}" "${to}${k}") (lib.subtractLists skip keys));
      hyper = "Super-C-Alt-";
      games = [ "/(?i)minecraft|vinegarhq|sober|roblox|steam_app_|gamescope|lutris|\\.exe$/" ];
      terms = [ "kitty" "foot" "Alacritty" "com.mitchellh.ghostty" "org.wezfurlong.wezterm" "org.gnome.Console" ];
      spaces = { "C-up" = "${hyper}up"; "C-down" = "${hyper}down"; "C-left" = "${hyper}left"; "C-right" = "${hyper}right"; }
        // lib.listToAttrs (lib.concatMap (n: [
          (lib.nameValuePair "C-${n}" "${hyper}${n}")
          (lib.nameValuePair "C-Shift-${n}" "${hyper}Shift-${n}")
        ]) [ "1" "2" "3" "4" "5" ]);
      conf = {
        keymap = [
          { name = "spaces"; exact_match = true; application.not = games; remap = spaces; }
          {
            name = "terminal"; exact_match = true; application.only = terms;
            remap = {
              "Super-left" = "home"; "Super-right" = "end";
              "Alt-left" = "Alt-b"; "Alt-right" = "Alt-f";
              "Super-backspace" = "C-u"; "Alt-backspace" = "C-w";
            };
          }
          {
            name = "browsers"; exact_match = true;
            application.only = [ "firefox" "chromium-browser" "Chromium" "google-chrome" "brave-browser" "zen" ];
            remap = { "Super-leftbrace" = "Alt-left"; "Super-rightbrace" = "Alt-right"; };
          }
          {
            name = "apps"; exact_match = true; application.not = terms ++ games;
            remap = map' "Super-" "C-" [ "q" "h" "m" ]
              // map' "Super-Shift-" "C-Shift-" [ "3" "4" "5" ]
              // map' "Super-Alt-" "C-Alt-" [ "h" ]
              // {
                "Super-Alt-i" = "C-Shift-i"; "Super-Alt-j" = "C-Shift-j"; "Super-Alt-c" = "C-Shift-c";
                "Super-left" = "home"; "Super-right" = "end"; "Super-up" = "C-home"; "Super-down" = "C-end";
                "Super-Shift-left" = "Shift-home"; "Super-Shift-right" = "Shift-end";
                "Super-Shift-up" = "C-Shift-home"; "Super-Shift-down" = "C-Shift-end";
                "Super-backspace" = [ "Shift-home" "backspace" ];
                "Alt-left" = "C-left"; "Alt-right" = "C-right"; "Alt-up" = "C-up"; "Alt-down" = "C-down";
                "Alt-Shift-left" = "C-Shift-left"; "Alt-Shift-right" = "C-Shift-right";
                "Alt-Shift-up" = "C-Shift-up"; "Alt-Shift-down" = "C-Shift-down";
                "Alt-backspace" = "C-backspace"; "Alt-delete" = "C-delete";
                "C-a" = "home"; "C-e" = "end";
              };
          }
        ];
      };
    in {
      Unit = {
        Description = "Super-based keyboard shortcuts";
        PartOf = [ "graphical-session.target" ];
      };
      Service = {
        ExecCondition = "${pkgs.bash}/bin/sh -c '! test -e %h/.local/state/lazure-settings/keys-off'";
        ExecStart = "${pkgs.xremap}/bin/xremap --watch=device ${pkgs.writeText "lazure-keys.yml" (builtins.toJSON conf)}";
        Restart = "on-failure";
        RestartSec = 3;
      };
    };
  })
  ]);
}
