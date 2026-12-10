# Idle handling (hypridle) and screen lock (hyprlock).
{ ... }:
{
  programs.hyprlock.enable = true;

  services.hypridle = {
    enable = true;
  };

  home-manager.users.pj = {
    home.file.".config/hypr/hypridle.conf".source = ./hypridle.conf;
  };
}
