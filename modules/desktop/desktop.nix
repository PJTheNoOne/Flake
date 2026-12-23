# The graphical desktop: niri window manager and everything around it.
# If it only matters when you are sitting at the screen, it lives here.
{ ... }:
{
  imports = [
    ./niri/niri.nix                     # window manager, portals, Xwayland, session tools
    ./login.nix                         # ly login screen + keyring
    ./idle-lock/idle-lock.nix           # hypridle + hyprlock
    ./audio.nix                         # pipewire
    ./sudo-mic-mute.nix                 # mute mic while sudo runs
    ./waybar/waybar.nix                 # status bar
    ./quickshell/quickshell.nix         # QML shell: launcher (apps, windows, themes)
    ./ghostty/ghostty.nix               # terminal
    ./file-manager.nix                  # nautilus
    ./fonts.nix
    ./theme-switcher/theme-switcher.nix # runtime colour themes for ghostty/waybar/qt
  ];
}
