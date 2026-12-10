# Nautilus file manager, with "open in terminal" and gvfs (trash, network mounts, phones).
{ pkgs, ... }:
{
  services.gvfs.enable = true;
  programs.nautilus-open-any-terminal.enable = true;

  home-manager.users.pj = {
    home.packages = with pkgs; [
      nautilus
    ];
  };
}
