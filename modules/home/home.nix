# Home Manager: everything that lives in pj's home directory and is not
# part of the desktop/window manager or of an optional feature.
{ inputs, ... }:
{
  imports = [
    inputs.home-manager.nixosModules.home-manager
    ./shell.nix
    ./neovim/neovim.nix
    ./packages.nix
    ./default-apps.nix
  ];

  home-manager.useGlobalPkgs = true;
  home-manager.useUserPackages = true;

  home-manager.users.pj = {
    home.username = "pj";
    home.homeDirectory = "/home/pj";

    home.stateVersion = "26.11";
    programs.home-manager.enable = true;
  };
}
