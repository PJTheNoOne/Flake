# Mute the default microphone while any sudo process is running, then put
# it back when the last one exits. Only unmutes if this service did the
# muting, so a mic you muted yourself stays muted.
#
# TODO: only `sudo` is watched. Other password prompts don't mute the mic yet:
#   - su, run0, pkexec, doas: add their names to the pgrep pattern.
#   - hyprlock (lock screen): add `hyprlock` to the pgrep pattern.
#   - Graphical polkit prompts: polkit is enabled, but detecting the dialog
#     means watching whichever polkit agent draws it; pick one first.
#   - Keyring prompts (gnome-keyring / gcr): possible, but more work.
{ pkgs, ... }:
let
  watcher = pkgs.writeShellApplication {
    name = "sudo-mic-mute";
    runtimeInputs = [ pkgs.procps pkgs.wireplumber pkgs.gnugrep pkgs.coreutils ];
    text = ''
      src="@DEFAULT_AUDIO_SOURCE@"
      we_muted=0

      unmute_if_ours() {
        if [ "$we_muted" = 1 ]; then
          wpctl set-mute "$src" 0 || true
          we_muted=0
        fi
      }
      trap 'unmute_if_ours; exit 0' INT TERM

      while true; do
        if pgrep -x sudo >/dev/null; then
          if [ "$we_muted" = 0 ] && ! wpctl get-volume "$src" | grep -q MUTED; then
            wpctl set-mute "$src" 1 && we_muted=1
          fi
        else
          unmute_if_ours
        fi
        sleep 1
      done
    '';
  };
in
{
  home-manager.users.pj.systemd.user.services.sudo-mic-mute = {
    Unit = {
      Description = "Mute the microphone while sudo is running";
      After = [ "pipewire.service" "wireplumber.service" ];
    };
    Service = {
      ExecStart = "${watcher}/bin/sudo-mic-mute";
      Restart = "on-failure";
    };
    Install.WantedBy = [ "default.target" ];
  };
}
