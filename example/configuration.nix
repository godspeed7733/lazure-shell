{ ... }:
{
  boot.loader.systemd-boot.enable = true;
  fileSystems."/" = { device = "/dev/disk/by-label/nixos"; fsType = "ext4"; };
  networking.hostName = "lazure";
  networking.networkmanager.enable = true;

  services.displayManager.sddm = { enable = true; wayland.enable = true; };
  services.displayManager.defaultSession = "hyprland";

  users.users.alice = {
    isNormalUser = true;
    extraGroups = [ "wheel" "networkmanager" ];
  };

  programs.lazure-shell = {
    enable = true;
    users = [ "alice" ];
    openFirewall = true;
  };

  home-manager.useGlobalPkgs = true;
  home-manager.useUserPackages = true;
  home-manager.users.alice = {
    home.stateVersion = "26.05";
    programs.lazure-shell = {
      enable = true;
      keyboardLayout = "us";
    };
  };

  system.stateVersion = "26.05";
}
