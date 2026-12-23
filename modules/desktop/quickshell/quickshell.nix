# Quickshell: the desktop shell, written in QML. It is the launcher (apps,
# windows, files, themes and power; see config/Launcher.qml) and the status
# bar, which shows while niri's overview is open (config/Bar.qml).
#
# config/ is linked "live" (out of store) into ~/.config/quickshell, and
# Quickshell reloads QML as you save it, so edits apply without a rebuild.
# The launcher's helper commands below do need a rebuild when changed.
{ pkgs, ... }:
let
  # fzf + fre ranking for every launcher tab
  launcher-rank = pkgs.writeShellApplication {
    name = "launcher-rank";
    runtimeInputs = with pkgs; [ coreutils gawk fzf fre ];
    text = builtins.readFile ./scripts/launcher-rank.sh;
  };

  # Launcher providers: `<name> list` and `<name> run KEY`
  launcher-windows = pkgs.writeShellApplication {
    name = "launcher-windows";
    runtimeInputs = [ pkgs.jq ];
    inheritPath = true; # use the session's niri binary
    text = builtins.readFile ./scripts/launcher-windows.sh;
  };

  launcher-files = pkgs.writeShellApplication {
    name = "launcher-files";
    runtimeInputs = with pkgs; [ coreutils gawk gnused fd xdg-utils ];
    inheritPath = true; # nautilus comes from the system profile
    text = builtins.readFile ./scripts/launcher-files.sh;
  };

  launcher-themes = pkgs.writeShellApplication {
    name = "launcher-themes";
    runtimeInputs = with pkgs; [ coreutils jq ];
    inheritPath = true; # theme-switch comes from the Home Manager profile
    text = builtins.readFile ./scripts/launcher-themes.sh;
  };

  launcher-power = pkgs.writeShellApplication {
    name = "launcher-power";
    runtimeInputs = with pkgs; [ gawk ];
    inheritPath = true; # systemctl, busctl, hyprlock and niri from the system
    text = builtins.readFile ./scripts/launcher-power.sh;
  };

  # Restart Quickshell as a child of niri, the way spawn-at-startup runs it,
  # so it doesn't depend on (or die with) the terminal you ran this from.
  # Useful when a live reload caught the config half-changed (a git switch
  # or rebase) and left it broken.
  qs-restart = pkgs.writeShellApplication {
    name = "qs-restart";
    inheritPath = true; # qs and niri from the session
    text = ''
      qs kill >/dev/null 2>&1 || true # nothing to kill is fine
      niri msg action spawn -- qs
    '';
  };
in
{
  imports = [ ./shortcuts.nix ]; # extra Apps-tab entries (web apps, commands)

  # The bar's battery item reads UPower (shown only on machines with a battery).
  services.upower.enable = true;

  home-manager.users.pj = { config, ... }: {
    home.packages = [
      pkgs.quickshell
      launcher-rank
      launcher-windows
      launcher-files
      launcher-themes
      launcher-power
      qs-restart
    ];

    # btop: opened by the bar's CPU, memory and temperature items. The "TTY"
    # theme draws with the terminal's 16 ANSI colours, so it follows whatever
    # palette the theme switcher gave ghostty; no per-theme btop files needed.
    # (btop can't save in-app setting changes over this read-only file.)
    programs.btop = {
      enable = true;
      settings = {
        color_theme = "TTY";
        theme_background = false; # the terminal's own background
      };
    };
    # Replace the btop.conf btop wrote itself on first run.
    xdg.configFile."btop/btop.conf".force = true;

    xdg.configFile."quickshell".source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/nix/modules/desktop/quickshell/config";
  };
}
