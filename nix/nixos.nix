{ config, lib, pkgs, ... }:
let
  cfg = config.programs.lazure-shell;
in
{
  options.programs.lazure-shell = {
    enable = lib.mkEnableOption "the system services used by Lazure Shell";

    users = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [ "alice" ];
      description = "Users added to the input and uinput groups. The Super shortcuts and the trackpad gestures need this.";
    };

    openFirewall = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Open port 53317 (TCP and UDP) so nearby devices can find this computer with LazDrop.";
    };

    kdeconnect.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Install KDE Connect and open its ports.";
    };

    screenMirroring.enable = lib.mkEnableOption "the AirPlay receiver (UxPlay) for iPhone screen mirroring, and open its ports";
  };

  config = lib.mkIf cfg.enable (lib.mkMerge [
    {
      programs.hyprland.enable = true;
      programs.dconf.enable = true;
      security.polkit.enable = true;
      security.rtkit.enable = true;

      security.pam.services.hyprlock = { };
      security.pam.services.quickshell-lock = { };
      security.pam.services.quickshell-fprint = lib.mkIf config.services.fprintd.enable {
        unixAuth = false;
        fprintAuth = true;
      };

      services.pipewire = {
        enable = true;
        alsa.enable = true;
        pulse.enable = true;
        wireplumber.extraConfig."11-bluetooth-autoswitch"."wireplumber.settings"."bluetooth.autoswitch-to-headset-profile" = true;
      };

      hardware.bluetooth.enable = lib.mkDefault true;
      hardware.uinput.enable = true;

      services.flatpak.enable = lib.mkDefault true;
      services.gvfs.enable = lib.mkDefault true;
      services.udisks2.enable = lib.mkDefault true;
      services.upower.enable = lib.mkDefault true;
      services.power-profiles-daemon.enable = lib.mkDefault true;

      xdg.portal = {
        enable = true;
        extraPortals = [ pkgs.xdg-desktop-portal-gtk pkgs.xdg-desktop-portal-termfilechooser ];
        config = lib.genAttrs [ "common" "hyprland" ] (_: {
          default = lib.mkDefault [ "hyprland" "gtk" ];
          "org.freedesktop.impl.portal.FileChooser" = [ "termfilechooser" ];
        });
      };

      users.users = lib.genAttrs cfg.users (_: { extraGroups = [ "input" "uinput" ]; });
    }

    (lib.mkIf cfg.openFirewall {
      networking.firewall.allowedTCPPorts = [ 53317 ];
      networking.firewall.allowedUDPPorts = [ 53317 ];
    })

    (lib.mkIf cfg.kdeconnect.enable { programs.kdeconnect.enable = true; })

    (lib.mkIf cfg.screenMirroring.enable {
      environment.systemPackages = [ pkgs.uxplay ];
      services.avahi = {
        enable = true;
        nssmdns4 = true;
        openFirewall = true;
        publish = { enable = true; userServices = true; addresses = true; };
      };
      networking.firewall.allowedTCPPorts = [ 7100 7101 7102 ];
      networking.firewall.allowedUDPPorts = [ 7100 7101 7102 ];
    })
  ]);
}
