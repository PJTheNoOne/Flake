# Fonts: every Nerd Font (used by waybar icons) + Protomolecule (used by ghostty)
# + the oldschool PC fonts (CP437 "PxPlus IBM VGA 9x16", used by the launcher).
{ lib, pkgs, ... }:
{
  fonts.packages = builtins.filter lib.attrsets.isDerivation (builtins.attrValues pkgs.nerd-fonts)
    ++ [ pkgs.ultimate-oldschool-pc-font-pack ];

  home-manager.users.pj = {
    home.packages = [
      (import ../../packages/protomolecule.nix { inherit pkgs; })
    ];
  };
}
