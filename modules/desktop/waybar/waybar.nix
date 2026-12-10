# Waybar status bar. Its config files sit next to this file.
{ pkgs, ... }:
{
  home-manager.users.pj = {
    home.packages = with pkgs; [
      waybar
    ];

    home.file.".config/waybar/config.jsonc".source = ./config.jsonc;
    home.file.".config/waybar/config-global.jsonc".source = ./config-global.jsonc;
    home.file.".config/waybar/style.css".source = ./style.css;
  };
}
