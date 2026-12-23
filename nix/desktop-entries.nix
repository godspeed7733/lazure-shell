{ config, lib, pkgs, ... }:
let
  cfg = config.programs.lazure-shell;
in
{
  config = lib.mkIf cfg.enable {
    xdg.desktopEntries.lazure-settings = {
      name = "System Settings";
      comment = "Wallpaper and dock customization";
      exec = "lazure-settings";
      icon = "lazure-settings";
      terminal = false;
      categories = [ "Settings" ];
      settings = {
        StartupWMClass = "quickshell";
     };
    };

    xdg.desktopEntries.lazure-calendar = {
      name = "Calendar";
      comment = "Calendar";
      exec = "lazure-ipc calendar toggle";
      icon = "lazure-calendar";
      terminal = false;
      categories = [ "Office" "Calendar" ];
    };

    xdg.desktopEntries.lazure-calculator = {
      name = "Calculator";
      comment = "Calculator";
      exec = "lazure-ipc calculator toggle";
      icon = "lazure-calculator";
      terminal = false;
      categories = [ "Utility" ];
    };

    xdg.desktopEntries.lazure-messages = {
      name = "Messages";
      comment = "Messages";
      exec = "lazure-ipc messages toggle";
      icon = "lazure-messages";
      terminal = false;
      categories = [ "Network" ];
    };

    xdg.desktopEntries.lazure-notes = {
      name = "Notes";
      comment = "Notes";
      exec = "lazure-ipc notes toggle";
      icon = "lazure-notes";
      terminal = false;
      categories = [ "Office" ];
    };

    xdg.desktopEntries.lazure-reminders = {
      name = "Reminders";
      comment = "Reminders";
      exec = "lazure-ipc reminders toggle";
      icon = "lazure-reminders";
      terminal = false;
      categories = [ "Office" ];
    };

    xdg.desktopEntries.lazure-clock = {
      name = "Clock";
      comment = "Clock";
      exec = "lazure-ipc clock toggle";
      icon = "lazure-clock";
      terminal = false;
      categories = [ "Utility" ];
    };

    xdg.desktopEntries.lazure-weather = {
      name = "Weather";
      comment = "Weather";
      exec = "lazure-ipc weather toggle";
      icon = "lazure-weather";
      terminal = false;
      categories = [ "Utility" ];
    };

    xdg.desktopEntries.lazure-activity = {
      name = "Activity Monitor";
      comment = "Activity Monitor";
      exec = "lazure-ipc activity toggle";
      icon = "lazure-activity";
      terminal = false;
      categories = [ "System" ];
    };

    xdg.desktopEntries.lazure-browser = {
      name = "Browser";
      comment = "Fast, private web browser";
      exec = "lazure-browser %U";
      icon = "lazure-browser";
      terminal = false;
      categories = [ "Network" "WebBrowser" ];
      mimeType = [ "text/html" "x-scheme-handler/http" "x-scheme-handler/https" ];
      settings = { StartupWMClass = "dev.lazure.Browser"; };
    };

    xdg.desktopEntries.lazure-store = {
      name = "Store";
      comment = "Browse and install apps (Flathub)";
      exec = "lazure-ipc store toggle";
      icon = "lazure-store";
      terminal = false;
      categories = [ "System" "PackageManager" ];
    };

    xdg.desktopEntries.lazure-files = {
      name = "Files";
      comment = "File manager";
      exec = "lazure-files %u";
      icon = "lazure-files";
      terminal = false;
      categories = [ "System" "FileManager" ];
      mimeType = [ "inode/directory" ];
    };

    xdg.desktopEntries.lazure-preview = {
      name = "Preview";
      comment = "View PDF documents";
      exec = "lazure-preview %f";
      icon = "lazure-preview";
      terminal = false;
      categories = [ "Office" "Viewer" ];
      mimeType = [ "application/pdf" ];
    };

    xdg.desktopEntries.lazure-photos = {
      name = "Photos";
      comment = "Browse your photos and videos";
      exec = "lazure-photos %f";
      icon = "lazure-photos";
      terminal = false;
      categories = [ "Graphics" "Photography" ];
      mimeType = [ "image/png" "image/jpeg" "image/webp" "image/gif" "image/bmp" "image/avif" "image/tiff" "image/heic"
                   "video/mp4" "video/x-matroska" "video/webm" "video/quicktime" "video/x-msvideo" ];
    };
  };
}
