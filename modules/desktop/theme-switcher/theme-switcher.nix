# Theme switcher: `theme-switch <name>` / `theme-switch-menu` recolour ghostty,
# waybar and Qt apps at runtime from palettes.json. Quickshell reads
# palettes.json and the active theme itself (quickshell/config/Theme.qml).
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
          procps
          glib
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

