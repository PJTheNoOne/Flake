# tf2vr-steam: start Titanfall 2 VR from Steam's Play button.
# Steam launch options: /run/current-system/sw/bin/tf2vr-steam %command%
# See ./tf2vr-steam.sh. Installed by modules/features/gaming.nix.
{ writeShellApplication, coreutils, gnugrep }:

writeShellApplication {
  name = "tf2vr-steam";
  runtimeInputs = [ coreutils gnugrep ];
  # Keep Steam's PATH: the command it hands us needs it.
  inheritPath = true;
  text = builtins.readFile ./tf2vr-steam.sh;
}
