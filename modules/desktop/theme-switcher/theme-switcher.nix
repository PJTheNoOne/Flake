# Theme switcher: `theme-switch <name>` / `theme-switch-menu` recolour, at
# runtime from palettes.json:
# - ghostty (and reload it), Qt apps (qt5ct/qt6ct palette);
# - GTK 4/libadwaita and GTK 3 apps (gtk.css; adw-gtk3 for GTK 3);
# - niri: borders, focus ring, shadow, tabs (niri/config.kdl includes the
#   generated theme.kdl);
# - Obsidian: a CSS snippet in each listed vault;
# - the wallpaper, through awww, when the theme names one.
#
# `theme-from-images` makes a theme (palette + wallpaper) from each image in
# themes/: drop an image there and run it (from-images.py has the details).
# Quickshell (launcher and bar) reads palettes.json and the active theme
# itself (quickshell/config/Theme.qml).
#
# Live from the repo, so edits apply without a rebuild: theme-switch runs
# switch.sh from this folder, and palettes.json and obsidian-vaults are
# linked out of the store. Only runtimeInputs changes need a rebuild.
# from-images.py runs from the repo the same way.
{ pkgs, ... }:

{
  home-manager.users.pj = { config, ... }:
  let
    dir = "${config.home.homeDirectory}/nix/modules/desktop/theme-switcher";
    live = file: config.lib.file.mkOutOfStoreSymlink "${dir}/${file}";
  in
  {
    home.packages = [
      # GTK 3 theme that takes libadwaita's named colours, so theme-switch's
      # gtk-3.0/gtk.css recolours GTK 3 apps (GIMP, Inkscape…) like GTK 4 ones.
      pkgs.adw-gtk3

      # Main theme-switching script
      (pkgs.writeShellApplication {
        name = "theme-switch";

        runtimeInputs = with pkgs; [
          coreutils
          gnugrep
          jq
          glib
          procps # pkill: tells ghostty to reload
          gawk # hsl(): the accent for Obsidian
        ];

        # The repo's switch.sh, not a store copy of it.
        text = ''
          exec bash ${dir}/switch.sh "$@"
        '';
      })

      # A theme from each image in themes/: ImageMagick extracts the
      # palette, from-images.py builds the theme into palettes.json.
      (pkgs.writeShellApplication {
        name = "theme-from-images";
        runtimeInputs = with pkgs; [ imagemagick python3 ];
        text = ''
          exec python3 -I ${dir}/from-images.py "$@"
        '';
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

    xdg.configFile."theme-switcher/palettes.json".source = live "palettes.json";
    xdg.configFile."theme-switcher/obsidian-vaults".source = live "obsidian-vaults";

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

