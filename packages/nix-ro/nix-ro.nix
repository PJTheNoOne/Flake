# nix-ro: run nix commands against a read-only store, no daemon needed.
# For Claude Code's bash sandbox; see ./nix-ro.sh for usage.
# Installed for every host via modules/features/dev/dev.nix.
{ writeShellApplication, git, coreutils }:

writeShellApplication {
  name = "nix-ro";
  runtimeInputs = [ git coreutils ];
  # Use the system's nix (and nix-store etc.), not a pinned copy.
  inheritPath = true;
  text = builtins.readFile ./nix-ro.sh;
}
