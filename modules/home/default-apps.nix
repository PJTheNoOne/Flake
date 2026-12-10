# Which app opens which kind of file/link.
{ ... }:
{
  home-manager.users.pj = {
    xdg.mimeApps = {
      enable = true;

      defaultApplications = {
        "text/html" = "app.zen_browser.zen";
        "x-scheme-handler/http" = "app.zen_browser.zen";
        "x-scheme-handler/https" = "app.zen_browser.zen";
        "x-scheme-handler/about" = "app.zen_browser.zen";
        "x-scheme-handler/unknown" = "app.zen_browser.zen";
      };
    };
  };
}
