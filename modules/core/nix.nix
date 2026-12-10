# Nix itself: flakes, downloads, garbage collection, rebuild aliases.
{ ... }:
{
  nix.settings.download-buffer-size = 524288000;
  nix.settings.experimental-features = [ "nix-command" "flakes" ];

  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 7d";
  };

  environment.shellAliases = {
        nixos-update="nix flake update && sudo nixos-rebuild switch --flake ~/nix/";
        nixos-update-offline="sudo nixos-rebuild switch --flake ~/nix/ --offline";
  };
}
