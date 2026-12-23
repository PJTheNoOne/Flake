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

  # Tap Super on its own to open the overview. niri can't bind a bare
  # modifier, so keyd turns a tap of Super (nothing else pressed) into F13,
  # while holding it still works as Super for every Mod bind. The default
  # keymap sends F13 as XF86Tools, which config.kdl binds to toggle-overview.
  services.keyd = {
    enable = true;
    keyboards.default = {
      ids = [ "*" ];
      settings.main = {
        leftmeta = "overload(meta, f13)";
        rightmeta = "overload(meta, f13)";
      };
    };
  };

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
      # Notifications: Quickshell is the notification server
      # (quickshell/config/Notifications.qml), so no mako.

      xdg-desktop-portal-gtk
      xdg-desktop-portal-gnome

      awww
      xwayland
      xwayland-satellite

      wl-clipboard
    ];
  };
}
