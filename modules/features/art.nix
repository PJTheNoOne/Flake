# Art / media / making things: image, video, 3D, GIS, Cricut cutter.
# (commandblock's Intel GPU setup used to be here; it now lives in
#  hosts/commandblock/extend.nix.)
{ pkgs, ... }:
{
  home-manager.users.pj = {
    home.packages = with pkgs; [
      inkscape-with-extensions
      gimp
      rawtherapee
      ffmpeg
      mpv
      # davinci-resolve
      blender
      qgis
      ascii-draw # sketch layouts with box-drawing characters
    ];
  };

  services.udev.extraRules = ''
  # Cricut
  SUBSYSTEM=="usb", ATTR{idVendor}=="04b8", MODE="0666", GROUP="users"
'';
  users.users.pj = {
    extraGroups = [ "dialout" ];
  };
}
