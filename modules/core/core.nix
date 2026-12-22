# Base system that every host gets.
# Nothing in here is about the window manager or a specific hobby/feature.
{ ... }:
{
  imports = [
    ./nixpkgs.nix
    ./nix.nix
    ./networking.nix
    ./ssh.nix
    ./hardware.nix
    ./system.nix
    ./swap.nix       # swap file sized for hibernation
  ];
}
