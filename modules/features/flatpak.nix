# Flatpak apps (via nix-flatpak).
{ inputs, ... }:
{
  imports = [
    inputs.nix-flatpak.nixosModules.nix-flatpak
  ];

  services.flatpak.enable = true;
  services.flatpak.packages = [
    "com.orcaslicer.OrcaSlicer"
    "app.zen_browser.zen"
    "md.obsidian.Obsidian"
    "com.spotify.Client"
#    "com.visualstudio.code"
#    "net.nokyan.Resources"
#    "org.gaphor.Gaphor"
    "com.github.tchx84.Flatseal"
    "com.discordapp.Discord"
#    "org.localsend.localsend_app"
  ];
}
