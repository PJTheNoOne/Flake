# Everyday user packages that don't belong to the desktop or a feature group.
{ pkgs, pkgs-stable, ... }:
{
  home-manager.users.pj = {
    home.packages = with pkgs; [
      unzip
      #fzf #fuzzy finder
      #onlyoffice-desktopeditors
      #pdfarranger
      pciutils
      prismlauncher
      solaar
      bluetui
      net-tools
      wiremix
      pkgs-stable.freecad
      usbutils
      appimage-run
      ripgrep
      chromium
      (import ../../packages/texowl.nix { inherit pkgs; })  # offline LaTeX editor (AppImage)
    ];
  };
}
