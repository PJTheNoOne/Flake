# Launcher shortcuts: extra entries for the launcher's Apps tab.
#
# Each shortcut is an ordinary .desktop file (Home Manager's
# xdg.desktopEntries), so the launcher finds it like any installed app, with
# fuzzy search, usage ranking and icons, and file managers' "Open with" and
# other launchers see it too. Add one below and rebuild.
#
# Two helpers:
#   webApp  a website in its own Chromium window (no tabs or address bar)
#   command any command line
# Both take: name, comment ? "", icon ? null, keywords ? [ ].
# `icon` is an icon-theme name or an absolute path to a PNG/SVG. Without one
# the launcher shows the name's first letter.
{ lib, ... }:
let
  entry = { name, exec, comment ? "", icon ? null, keywords ? [ ], terminal ? false }: {
    inherit name exec icon terminal;
    comment = lib.mkIf (comment != "") comment;
    type = "Application";
    # Desktop-file lists end with ";"; the launcher searches Keywords too.
    settings = lib.mkIf (keywords != [ ]) { Keywords = lib.concatStringsSep ";" keywords + ";"; };
  };

  webApp = { url, ... }@args:
    entry (builtins.removeAttrs args [ "url" ] // { exec = "chromium --app=${url}"; });

  command = { command, ... }@args:
    entry (builtins.removeAttrs args [ "command" ] // { exec = command; });
in
{
  home-manager.users.pj.xdg.desktopEntries = {
    # Keychron's keyboard configurator. It talks to the keyboard over WebHID,
    # which needs a Chromium-based browser and hidraw access (the VIA udev
    # rules in core/hardware.nix grant that).
    keychron-launcher = webApp {
      name = "Keychron Launcher";
      url = "https://launcher.keychron.com";
      comment = "Configure Keychron keyboards: keymaps, lighting, firmware";
      keywords = [ "keyboard" "keymap" "macro" "firmware" "via" ];
    };

    # Example of a plain command shortcut:
    # btop = command {
    #   name = "btop";
    #   command = "btop";
    #   terminal = true; # the launcher opens terminal entries in ghostty
    #   keywords = [ "system" "monitor" "cpu" ];
    # };
  };
}
