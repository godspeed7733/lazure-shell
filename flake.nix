{
  description = "Lazure Shell: a liquid glass desktop shell for Hyprland, built with Quickshell";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { self, nixpkgs, home-manager }:
    let
      system = "x86_64-linux";
      example = nixpkgs.lib.nixosSystem {
        inherit system;
        modules = [
          self.nixosModules.default
          home-manager.nixosModules.home-manager
          ./example/configuration.nix
          { home-manager.sharedModules = [ self.homeManagerModules.default ]; }
        ];
      };
    in
    {
      homeManagerModules.default = import ./nix/home.nix;
      nixosModules.default = import ./nix/nixos.nix;

      packages.${system}.default = nixpkgs.legacyPackages.${system}.callPackage ./nix/shell.nix { };
      checks.${system}.example = example.config.system.build.toplevel;
    };
}
