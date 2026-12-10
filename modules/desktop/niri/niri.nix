# niri window manager.
# config.kdl is linked "live" (out of store), so edits apply without a rebuild.
{ lib, pkgs, ... }:
{
  programs.niri = {
    enable = true;
  };

  # NixOS gives user services a Nix-store TZDIR, which niri passes on to every
  # app it launches. Flatpak only recognises /etc/localtime when it points
  # inside $TZDIR, and /etc/localtime points into /etc/zoneinfo, so Flatpak
  # apps fall back to UTC. Match the TZDIR set in /etc/set-environment.
  systemd.user.services.niri.environment.TZDIR = lib.mkForce "/etc/zoneinfo";

  xdg.portal = {
    enable = true;
    xdgOpenUsePortal = true;
  };

  services.xserver.enable = true;

  home-manager.users.pj = { config, ... }: {
    home.file.".config/niri/config.kdl".source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/nix/modules/desktop/niri/config.kdl";
    #home.file.".config/niri/config.kdl".source = ./config.kdl;

    home.packages = with pkgs; [
      nirimod
      # niri
      wireplumber
      playerctl
      brightnessctl
      #swaylock
      mako

      xdg-desktop-portal-gtk
      xdg-desktop-portal-gnome

      awww
      xwayland
      xwayland-satellite

      wl-clipboard
    ];
  };
}
