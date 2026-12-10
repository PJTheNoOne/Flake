# Fonts: every Nerd Font (used by waybar icons) + Protomolecule (used by ghostty).
{ lib, pkgs, ... }:
{
  fonts.packages = builtins.filter lib.attrsets.isDerivation (builtins.attrValues pkgs.nerd-fonts);

  home-manager.users.pj = {
    home.packages = [
      (import ../../packages/protomolecule.nix { inherit pkgs; })
    ];
  };
}
