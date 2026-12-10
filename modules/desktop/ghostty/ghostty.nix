# Ghostty terminal.
# (Colours come from theme-switcher; ./config is an old unused config file.)
{ ... }:
{
  home-manager.users.pj = {
    #home.file.".config/ghostty/config".source = ./config;

    programs.ghostty = {
      enable = true;
      enableBashIntegration = true;
      settings = {
        term = "xterm-256color";
        font-family = "Protomolecule";
        font-size = 12;
        adjust-cell-width = "-6%";
        font-style-bold = "wght=600";
        config-file = "?/home/pj/.config/ghostty/theme-switcher.conf";
        theme = "Abernathy";
        background-opacity = "0.95";
      };
    };
  };
}
