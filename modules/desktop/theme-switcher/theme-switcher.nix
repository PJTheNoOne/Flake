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
# themes/ (from-images.py has the details). A user service watches the
# folder and runs it whenever an image is added, replaced or removed, so
# dropping a picture (or GIF, or video) there is enough.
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

    # A theme from each image in themes/: ImageMagick extracts the palette,
    # from-images.py builds the theme into palettes.json. ffmpeg turns
    # videos into GIFs; notify-send announces new themes.
    theme-from-images = pkgs.writeShellApplication {
      name = "theme-from-images";
      runtimeInputs = with pkgs; [ imagemagick python3 ffmpeg-headless libnotify ];
      text = ''
        exec python3 -I ${dir}/from-images.py "$@"
      '';
    };

    # Runs theme-from-images at login, then each time themes/ changes. It
    # waits until the folder has been quiet for 2 s, so a large copy, or
    # several files at once, is one run. Its own writes (palettes.json,
    # originals/) are outside the watched folder or in it only as renames
    # that settle within one run.
    theme-from-images-watch = pkgs.writeShellApplication {
      name = "theme-from-images-watch";
      runtimeInputs = [ pkgs.inotify-tools theme-from-images ];
      text = ''
        themes=${dir}/themes
        mkdir -p "$themes"
        # </dev/null: nothing it runs (ffmpeg) may read the event stream
        theme-from-images --notify </dev/null || true
        inotifywait --monitor --quiet --event close_write --event moved_to \
            --event moved_from --event delete "$themes" |
          while read -r _; do
            while read -r -t 2 _; do :; done # until 2 s without changes
            theme-from-images --notify </dev/null || true
          done
      '';
    };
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

      theme-from-images

      # Interactive theme selector: the Quickshell launcher's Themes tab
      (pkgs.writeShellApplication {
        name = "theme-switch-menu";
        inheritPath = true; # qs comes from the Home Manager profile
        text = ''
          qs ipc call launcher open themes
        '';
      })
    ];

    systemd.user.services.theme-from-images = {
      Unit.Description = "Make themes from images added to theme-switcher/themes";
      Service = {
        ExecStart = "${theme-from-images-watch}/bin/theme-from-images-watch";
        Restart = "on-failure";
      };
      Install.WantedBy = [ "default.target" ];
    };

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

