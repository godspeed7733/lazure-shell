{ config, lib, pkgs, ... }:
let
  cfg = config.programs.lazure-shell;

  quickshell = pkgs.symlinkJoin {
    name = "quickshell-with-multimedia";
    paths = [ pkgs.quickshell ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      for b in $out/bin/*; do
        wrapProgram "$b" \
          --prefix QML_IMPORT_PATH : "${pkgs.qt6.qtmultimedia}/lib/qt-6/qml" \
          --prefix NIXPKGS_QT6_QML_IMPORT_PATH : "${pkgs.qt6.qtmultimedia}/lib/qt-6/qml" \
          --prefix QT_PLUGIN_PATH : "${pkgs.qt6.qtmultimedia}/lib/qt-6/plugins"
      done
    '';
  };

  icons = pkgs.runCommand "lazure-icons" { } ''
    mkdir -p $out/share/icons/hicolor/scalable/apps
    cp ${../shell/icons/apps}/*.svg $out/share/icons/hicolor/scalable/apps/
  '';

  updater = pkgs.callPackage ./update.nix {
    inherit (cfg.updates) flake;
    standalone = !config.submoduleSupport.enable;
  };
in
{
  imports = [ ./desktop-entries.nix ./services.nix ./hyprland.nix ];

  options.programs.lazure-shell = {
    enable = lib.mkEnableOption "Lazure Shell";

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.callPackage ./shell.nix { };
      defaultText = lib.literalExpression "pkgs.callPackage ./shell.nix { }";
      description = "The Quickshell configuration, with compiled shaders.";
    };

    hyprland.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Configure Hyprland (shortcuts, window rules, blur, animations) for the shell.";
    };

    keyboardLayout = lib.mkOption {
      type = lib.types.str;
      default = "us";
      example = "hu,us";
      description = "Hyprland keyboard layout(s).";
    };

    terminal = lib.mkOption {
      type = lib.types.str;
      default = "kitty";
      description = "Command started by Ctrl+Super+T.";
    };

    superKeys.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Translate Super+C, Super+V, Super+arrows and similar shortcuts for applications (xremap).";
    };

    kdeconnect.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Run KDE Connect for the Phone page.";
    };

    theme.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Use the WhiteSur GTK theme, icons and cursors.";
    };

    updates.flake = lib.mkOption {
      type = lib.types.str;
      default = "/etc/nixos";
      example = "/home/alice/nixos#laptop";
      description = "Folder of the system flake that Software Update updates, with an optional #configuration name. The default name is the host name.";
    };

    defaultApps.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Open folders, images, videos and PDF files with the built-in apps.";
    };
  };

  config = lib.mkIf cfg.enable (lib.mkMerge [
    {
      home.packages = import ./scripts.nix { inherit pkgs lib config; } ++ [ quickshell icons updater ] ++ (with pkgs; [
        adwaita-icon-theme
        blueman
        brightnessctl
        cliphist
        curl
        ffmpeg
        glib
        grim
        hypridle
        hyprlock
        hyprpaper
        imagemagick
        jq
        libnotify
        networkmanagerapplet
        openssl
        pavucontrol
        playerctl
        poppler-utils
        qt6.qtwayland
        ripgrep
        slurp
        wayvnc
        wf-recorder
        wl-clipboard
        wlsunset
        wtype
        xdg-utils

        inter
        jetbrains-mono
        league-gothic
        nerd-fonts.jetbrains-mono
        noto-fonts
        noto-fonts-color-emoji
        nunito
        roboto-slab
        source-serif
      ]);

      home.sessionVariables.QT_QPA_PLATFORM = lib.mkDefault "wayland;xcb";

      xdg.configFile."quickshell/lazure".source = cfg.package;

      xdg.configFile."hypr/hyprpaper.conf".text = lib.mkDefault "splash = false\n";

      xdg.configFile."hypr/hyprlock.conf".text = lib.mkDefault ''
        background {
          monitor =
          path = ${config.home.homeDirectory}/.local/state/lazure-settings/current-wallpaper
        }
        label {
          monitor =
          text = $TIME
          font_size = 120
          font_family = Inter Bold
          position = 0, 350
          halign = center
          valign = center
        }
        input-field {
          monitor =
          size = 170, 40
          outline_thickness = 1
          placeholder_text = Enter Password
          position = 0, -450
          halign = center
          valign = center
          rounding = 30
          fade_on_empty = false
        }
      '';

      fonts.fontconfig = {
        enable = true;
        defaultFonts = {
          sansSerif = lib.mkDefault [ "Inter" "Noto Sans" ];
          monospace = lib.mkDefault [ "JetBrainsMono Nerd Font" ];
        };
      };

      services.hyprpolkitagent.enable = lib.mkDefault true;

      programs.kitty = {
        enable = lib.mkDefault true;
        font = { name = lib.mkDefault "JetBrainsMono Nerd Font"; size = lib.mkDefault 13; };
        settings = {
          window_padding_width = lib.mkDefault "30 10 10 10";
          background_opacity = lib.mkDefault "0.90";
        };
        keybindings = {
          "super+c" = "copy_to_clipboard";
          "super+v" = "paste_to_clipboard";
          "super+t" = "new_tab";
          "super+w" = "close_tab";
          "super+n" = "new_os_window";
          "super+k" = "clear_terminal to_cursor active";
          "super+equal" = "change_font_size all +1.0";
          "super+minus" = "change_font_size all -1.0";
          "super+0" = "change_font_size all 0";
          "super+shift+right" = "next_tab";
          "super+shift+left" = "previous_tab";
        };
      };

      dconf.settings."org/gnome/desktop/wm/preferences".button-layout = lib.mkDefault "close,minimize,maximize:";
    }

    (lib.mkIf cfg.kdeconnect.enable {
      services.kdeconnect = { enable = true; indicator = false; };
      systemd.user.services.kdeconnect.Service.Environment = [ "QT_QPA_PLATFORM=wayland" ];
    })

    (lib.mkIf cfg.theme.enable {
      gtk = {
        enable = true;
        theme = { name = lib.mkDefault "WhiteSur-Light"; package = lib.mkDefault pkgs.whitesur-gtk-theme; };
        iconTheme = { name = lib.mkDefault "WhiteSur"; package = lib.mkDefault pkgs.whitesur-icon-theme; };
        gtk3.extraConfig.gtk-decoration-layout = "close,minimize,maximize:";
        gtk4.extraConfig.gtk-decoration-layout = "close,minimize,maximize:";
      };
      home.pointerCursor = {
        enable = true;
        name = lib.mkDefault "WhiteSur-cursors";
        package = lib.mkDefault pkgs.whitesur-cursors;
        size = lib.mkDefault 24;
        gtk.enable = true;
      };
      xdg.configFile."gtk-4.0/lazure-buttons.css".source = ./gtk-buttons.css;
      home.activation.lazureGtkButtons = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        f="$HOME/.config/gtk-4.0/gtk.css"
        if [ ! -L "$f" ] && ! grep -qs lazure-buttons "$f"; then
          run mkdir -p "$HOME/.config/gtk-4.0"
          old="$(cat "$f" 2>/dev/null || true)"
          printf "@import 'lazure-buttons.css';\n%s\n" "$old" > "$f.new" && run mv "$f.new" "$f"
        fi
      '';
    })

    (lib.mkIf cfg.defaultApps.enable {
      xdg.mimeApps = {
        enable = true;
        defaultApplications = {
          "inode/directory" = [ "lazure-files.desktop" ];
          "application/pdf" = [ "lazure-preview.desktop" ];
        } // lib.genAttrs [
          "image/png" "image/jpeg" "image/webp" "image/gif" "image/avif" "image/heic"
          "video/mp4" "video/x-matroska" "video/webm" "video/quicktime"
        ] (_: [ "lazure-photos.desktop" ]);
      };
    })
  ]);
}
