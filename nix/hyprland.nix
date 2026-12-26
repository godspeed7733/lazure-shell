{ config, lib, pkgs, ... }:
let
  cfg = config.programs.lazure-shell;
in
{
  config = lib.mkIf (cfg.enable && cfg.hyprland.enable) {
    wayland.windowManager.hyprland = {
      enable = true;
      configType = "hyprlang";

      plugins = [ (pkgs.hyprlandPlugins.hyprbars.overrideAttrs {
        postPatch = ''
          sed -i -e '/Dragging initiated on/a Config::Supplementary::executor()->spawn(std::format("lazure-arrange press 0x{:x}", (uintptr_t)m_pWindow.lock().get()));' \
                 -e '/Dragging ended on/a Config::Supplementary::executor()->spawn("lazure-arrange release");' \
                 -e '/::onMouseButton/,/return;/s/!inputIsValid()/!m_bDraggingThis \&\& !inputIsValid()/' \
                 -e '/::handleUpEvent/,/return;/s/if (m_pWindow/if (!m_bDraggingThis \&\& m_pWindow/' barDeco.cpp
        '';
      }) ];

      settings = {
        "$mod" = "SUPER";
        monitor = lib.mkDefault ",preferred,auto,1";

        env = [
          "XCURSOR_THEME,WhiteSur-cursors"
          "XCURSOR_SIZE,24"
          "QT_QPA_PLATFORMTHEME,gtk3"
        ];

        input = {
          kb_layout = cfg.keyboardLayout;
          follow_mouse = 1;
          touchpad = { natural_scroll = true; "tap-to-click" = true; clickfinger_behavior = true; };
        };

        gesture = [
          "3, horizontal, workspace"
          "3, pinch, cursorZoom, 1, live"
        ];

        bindm = [
          "$mod CTRL, mouse:272, movewindow"
          "$mod, mouse:273, resizewindow"
        ];

        bindn = [
          ", mouse:273, exec, lazure-desktop-click"
          ", mouse:272, exec, lazure-arrange press"
        ];

        bind = [
          "$mod, SPACE, exec, lazure-ipc spotlight toggle"
          "$mod CTRL, SPACE, exec, lazure-ipc emoji toggle"
          "$mod ALT, SPACE, exec, lazure-files"
          "$mod, Tab, exec, lazure-ipc switcher next"
          "$mod SHIFT, Tab, exec, lazure-ipc switcher prev"
          "$mod, code:49, exec, lazure-cycle-app next"
          "$mod SHIFT, code:49, exec, lazure-cycle-app prev"
          "$mod, Q, exec, lazure-close-window"
          "$mod, H, exec, lazure-ipc genie hideApp"
          "$mod ALT, H, exec, lazure-ipc genie hideOthers"
          "$mod, M, exec, lazure-ipc genie minimize"
          "$mod ALT, Escape, exec, lazure-ipc forcequit toggle"
          "$mod ALT SHIFT, Escape, forcekillactive"
          "$mod CTRL, F, fullscreen, 0"
          "$mod CTRL, Q, exec, lazure-lock"
          "$mod SHIFT, code:12, exec, lazure-ipc screenshot full"
          "$mod SHIFT, code:13, exec, lazure-ipc screenshot region"
          "$mod SHIFT, code:14, exec, lazure-ipc screenshot toolbar"
          ", Print, exec, lazure-ipc screenshot full"
          "SHIFT, Print, exec, lazure-ipc screenshot region"
          "CTRL, Print, exec, lazure-ipc screenshot toolbar"
          "$mod CTRL ALT, up, exec, lazure-ipc mission toggle"
          "$mod CTRL ALT, down, exec, lazure-ipc mission app"
          "$mod CTRL ALT, left, workspace, e-1"
          "$mod CTRL ALT, right, workspace, e+1"
          "$mod CTRL ALT, code:10, workspace, 1"
          "$mod CTRL ALT, code:11, workspace, 2"
          "$mod CTRL ALT, code:12, workspace, 3"
          "$mod CTRL ALT, code:13, workspace, 4"
          "$mod CTRL ALT, code:14, workspace, 5"
          "$mod CTRL ALT SHIFT, code:10, movetoworkspace, 1"
          "$mod CTRL ALT SHIFT, code:11, movetoworkspace, 2"
          "$mod CTRL ALT SHIFT, code:12, movetoworkspace, 3"
          "$mod CTRL ALT SHIFT, code:13, movetoworkspace, 4"
          "$mod CTRL ALT SHIFT, code:14, movetoworkspace, 5"
          "$mod CTRL, left, exec, lazure-arrange left"
          "$mod CTRL, right, exec, lazure-arrange right"
          "$mod CTRL, up, exec, lazure-arrange top"
          "$mod CTRL, down, exec, lazure-arrange bottom"
          "$mod CTRL, U, exec, lazure-arrange tl"
          "$mod CTRL, I, exec, lazure-arrange tr"
          "$mod CTRL, J, exec, lazure-arrange bl"
          "$mod CTRL, K, exec, lazure-arrange br"
          "$mod CTRL, Return, exec, lazure-arrange fill"
          "$mod CTRL, C, exec, lazure-arrange center"
          "$mod CTRL, R, exec, lazure-arrange restore"
          "$mod CTRL, M, exec, lazure-zoom"
          "$mod CTRL, A, exec, lazure-ipc launchpad toggle"
          "$mod CTRL, E, exec, lazure-ipc stage toggle"
          "$mod CTRL, N, exec, lazure-ipc notifcenter toggle"
          "$mod CTRL, S, exec, lazure-ipc sori talk"
          "$mod CTRL, H, exec, lazure-ipc genie restoreLast"
          "$mod CTRL, T, exec, ${cfg.terminal}"
          "$mod CTRL, V, togglefloating"
          "$mod CTRL, L, exec, lazure-layout-toggle"
          "$mod CTRL, W, exec, lazure-ipc widgets edit"
          "$mod CTRL, D, exec, lazure-appearance toggle"
          "$mod CTRL, G, exec, lazure-gaming-toggle"
          "$mod CTRL, comma, exec, lazure-settings"
          "$mod SHIFT, mouse:275, movetoworkspace, -1"
          "$mod SHIFT, mouse:276, movetoworkspace, +1"
          "$mod, mouse_up, exec, lazure-dock-resize up"
          "$mod, mouse_down, exec, lazure-dock-resize down"
          ", XF86AudioMute, exec, wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"
        ];

        bindrn = [
          ", Caps_Lock, exec, lazure-ipc caps refresh"
          ", mouse:272, exec, lazure-arrange release"
        ];

        bindr = [
          "$mod, Super_L, exec, lazure-ipc switcher release"
          ", XF86AudioLowerVolume, exec, wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%-"
          ", XF86AudioRaiseVolume, exec, wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"
          ", XF86MonBrightnessUp, exec, lazure-brightness up"
          ", XF86MonBrightnessDown, exec, lazure-brightness down"
        ];

        exec-once = [
          "lazure-lock --wait"
          "lazure-window-anim apply"
          "lazure-layout apply"
          "lazure-idle-apply"
          "wl-paste --type text --watch cliphist -max-items 200 store"
          "lazure-input-restore"
          "lazure-font apply"
          "hyprpaper"
          "lazure-set-wallpaper --restore"
          "dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP DISPLAY HYPRLAND_INSTANCE_SIGNATURE && (pkill -x kdeconnectd; sleep 0.5; systemctl --user restart kdeconnect.service; systemctl --user restart sori.service; systemctl --user restart lazure-keys.service; systemctl --user try-restart tetherd.service)"
        ];

        exec = [ "lazure-layout apply" "lazure-trackpad apply" ];

        general = {
          snap = { enabled = true; window_gap = 8; monitor_gap = 8; };
          gaps_in = 4;
          gaps_out = 0;
          border_size = 0;
          "col.active_border" = "rgba(ffffffaa) rgba(cccccc66) 45deg";
          "col.inactive_border" = "rgba(59595966)";
        };

        decoration = {
          rounding = 37;
          rounding_power = 3.3;
          dim_special = 0;
          blur = {
            enabled = true; size = 2; passes = 2; noise = 0.008; contrast = 1.0; brightness = 1.0;
            vibrancy = 0.28; vibrancy_darkness = 0.0; ignore_opacity = true;
            new_optimizations = true;
          };
          active_opacity = 0.98;
          inactive_opacity = 0.85;
          shadow = {
            enabled = true; range = 30; render_power = 3; offset = "0 8";
            color = "rgba(00000059)"; color_inactive = "rgba(0000002b)";
          };
        };

        animations = {
          enabled = true;
          bezier = [
            "macEase, 0.16, 1, 0.3, 1"
            "smoothEase, 0.4, 0, 0.2, 1"
            "spring, 0.3, 0.9, 0.2, 1.0"
          ];
          animation = [
            "windows, 1, 5, macEase, popin 85%"
            "windowsOut, 1, 5, macEase, popin 85%"
            "border, 1, 5, default"
            "fade, 1, 5, macEase"
            "workspaces, 1, 6, spring, slidefade"
            "specialWorkspace, 0"
          ];
        };

        dwindle = { preserve_split = true; };

        misc = { allow_session_lock_restore = true; animate_manual_resizes = false; animate_mouse_windowdragging = false; };
        render = { direct_scanout = 2; };
      };

      extraConfig = ''
        source = ${config.home.homeDirectory}/.local/state/lazure-settings/hypr-language.conf
        windowrule {
          name = lazure-float-all
          match:class = .*
          float = on
        }
        windowrule {
          name = lazure-float-solid
          match:float = yes
          opacity = 1.0 override 1.0 override
        }
        # hyprlang noerror true
        plugin {
          hyprbars {
            bar_height = 30
            bar_color = rgb(2b2b2d)
            col.text = rgb(dcdcdf)
            bar_text_size = 11
            bar_text_font = Inter
            bar_text_weight = semibold
            bar_text_align = center
            bar_buttons_alignment = left
            bar_part_of_window = true
            bar_precedence_over_border = true
            bar_padding = 14
            bar_button_padding = 8
            icon_on_hover = true
            inactive_button_color = rgba(8e8e9380)
            on_double_click = lazure-zoom
            hyprbars-button = rgb(ff5f57), 13, ×, hyprctl dispatch killactive, rgba(0000008c)
            hyprbars-button = rgb(febc2e), 13, −, lazure-ipc genie minimize, rgba(0000008c)
            hyprbars-button = rgb(28c840), 13, +, lazure-zoom, rgba(0000008c)
          }
        }
        windowrule = hyprbars:no_bar 1, match:tag negative:titlebar
        windowrule = hyprbars:bar_color rgb(121212), match:class (?i)spotify
        windowrule = hyprbars:title_color rgb(dcdcdf), match:class (?i)spotify
        # hyprlang noerror false
        windowrule = float on, match:title (?i)uxplay
        windowrule = center on, match:title (?i)uxplay
        windowrule = size 420 860, match:title (?i)uxplay
        windowrule = float on, match:title ^System Settings$
        windowrule = center on, match:title ^System Settings$
        windowrule = size 760 680, match:title ^System Settings$
        windowrule = float on, match:title ^Calendar$
        windowrule = center on, match:title ^Calendar$
        windowrule = size 1100 720, match:title ^Calendar$
        windowrule = float on, match:title ^Calculator$
        windowrule = center on, match:title ^Calculator$
        windowrule = size 300 470, match:title ^Calculator$
        windowrule = float on, match:title ^About This Computer$
        windowrule = center on, match:title ^About This Computer$
        windowrule = size 400 640, match:title ^About This Computer$
        windowrule = float on, match:title ^Notes$
        windowrule = center on, match:title ^Notes$
        windowrule = size 920 620, match:title ^Notes$
        windowrule = float on, match:title ^Reminders$
        windowrule = center on, match:title ^Reminders$
        windowrule = size 900 640, match:title ^Reminders$
        windowrule = float on, match:title ^Clock$
        windowrule = center on, match:title ^Clock$
        windowrule = size 760 600, match:title ^Clock$
        windowrule = float on, match:title ^Weather$
        windowrule = center on, match:title ^Weather$
        windowrule = size 860 640, match:title ^Weather$
        windowrule = float on, match:title ^Activity Monitor$
        windowrule = center on, match:title ^Activity Monitor$
        windowrule = size 860 620, match:title ^Activity Monitor$
        windowrule = float on, match:title ^Preview$
        windowrule = center on, match:title ^Preview$
        windowrule = size 980 720, match:title ^Preview$
        windowrule = float on, match:title ^Photos$
        windowrule = center on, match:title ^Photos$
        windowrule = size 1100 720, match:title ^Photos$
        windowrule = float on, match:title ^Backups$
        windowrule = center on, match:title ^Backups$
        windowrule = size 1040 680, match:title ^Backups$
        windowrule = float on, match:title ^Quick Look$
        windowrule = center on, match:title ^Quick Look$
        windowrule = size 900 640, match:title ^Quick Look$
        windowrule = float on, match:title ^Force Quit Applications$
        windowrule = center on, match:title ^Force Quit Applications$
        windowrule = size 380 440, match:title ^Force Quit Applications$
        windowrule = float on, match:title ^Markup$
        windowrule = center on, match:title ^Markup$
        windowrule = size 1040 760, match:title ^Markup$
        windowrule = float on, match:title ^Open$
        windowrule = center on, match:title ^Open$
        windowrule = size 820 520, match:title ^Open$
        windowrule = float on, match:title ^Store$
        windowrule = center on, match:title ^Store$
        windowrule = size 1040 700, match:title ^Store$

        windowrule = float on, match:class pavucontrol
        windowrule = float on, match:class nm-connection-editor
        windowrule = float on, match:class gnome-system-monitor
        windowrule = float on, match:title ^(Picture-in-Picture)$
        windowrule = pin on, match:title ^(Picture-in-Picture)$

        windowrule = float on, match:class ^(pavucontrol|org.pulseaudio.pavucontrol)$
        windowrule = center on, match:class ^(pavucontrol|org.pulseaudio.pavucontrol)$
        windowrule = size 600 400, match:class ^(pavucontrol|org.pulseaudio.pavucontrol)$
        windowrule = opacity 0.9, match:class ^(pavucontrol|org.pulseaudio.pavucontrol)$
        layerrule = blur on, match:namespace quickshell-controlcenter
        layerrule = ignore_alpha 0.11, match:namespace quickshell-controlcenter
        layerrule = no_anim on, match:namespace quickshell-controlcenter
        layerrule = blur on, match:namespace ^quickshell-(switcher|mission|launchpad|center|banner|menu|osd|widgets|airpods|power|screentime)$
        layerrule = ignore_alpha 0.11, match:namespace ^quickshell-(switcher|mission|launchpad|center|banner|menu|osd|widgets|airpods|power|screentime)$
        layerrule = no_anim on, match:namespace ^quickshell-(switcher|mission|launchpad|center|banner|menu|osd|widgets|widgetedit)$

        layerrule = no_anim on, match:namespace quickshell-notch
        layerrule = no_anim on, match:namespace arrange
        layerrule = no_anim on, match:namespace genie
        layerrule = blur on, match:namespace quickshell-spotlight
        layerrule = ignore_alpha 0.11, match:namespace quickshell-spotlight

        layerrule = blur on, match:namespace quickshell-dock
        layerrule = ignore_alpha 0.11, match:namespace quickshell-dock

        windowrule = opacity 1.0, match:class ^dev\.lazure\.Browser$
      '';
    };
  };
}
