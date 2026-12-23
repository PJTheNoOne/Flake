# Theme switcher: `theme-switch <name>` / `theme-switch-menu` recolour ghostty,
# Qt apps and niri (borders, focus ring, shadow, tabs; niri/config.kdl
# includes the generated theme.kdl) at runtime from palettes.json, and set
# the theme's wallpaper through awww when it names one. Quickshell (launcher and bar)
# reads palettes.json and the active theme itself (quickshell/config/Theme.qml).
{ pkgs, ... }:

{
  home-manager.users.pj = {
    home.packages = [
      # Main theme-switching script
      (pkgs.writeShellApplication {
        name = "theme-switch";

        runtimeInputs = with pkgs; [
          coreutils
          gnugrep
          jq
          glib
          procps # pkill: tells ghostty to reload
        ];

        text = builtins.readFile ./switch.sh;
      })

      # Interactive theme selector: the Quickshell launcher's Themes tab
      (pkgs.writeShellApplication {
        name = "theme-switch-menu";
        inheritPath = true; # qs comes from the Home Manager profile
        text = ''
          qs ipc call launcher open themes
        '';
      })
    ];

    xdg.configFile."theme-switcher/palettes.json".source =
      ./palettes.json;

    qt = {
      enable = true;

      platformTheme.name = "qtct";
      style.name = "Fusion";

      qt5ctSettings = {
        Appearance = {
          style = "Fusion";
          custom_palette = true;
          color_scheme_path =
            "/home/pj/.config/theme-switcher/qt-colors.conf";
        };
      };

      qt6ctSettings = {
        Appearance = {
          style = "Fusion";
          custom_palette = true;
          color_scheme_path =
            "/home/pj/.config/theme-switcher/qt-colors.conf";
        };
      };
    };
  };
}

