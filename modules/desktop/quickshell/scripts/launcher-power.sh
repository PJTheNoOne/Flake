# launcher-power: launcher provider for lock, suspend, log out, reboot and
# power off.
#
#   launcher-power list       one TSV row per action, in a fixed order; the
#                             icon column is "glyph:<name>"
#   launcher-power run KEY    do action KEY
#
# Hibernate, hybrid sleep and reboot-to-firmware are listed only when logind
# says the machine can do them (hibernate needs a swap device big enough for
# RAM, and a resume= setting).

# logind's answer to Can<Action>: yes, no, challenge or na.
can() {
  busctl --system call org.freedesktop.login1 /org/freedesktop/login1 \
    org.freedesktop.login1.Manager "Can$1" 2>/dev/null | awk '{ gsub(/"/, "", $2); print $2 }'
}

# key, glyph, title, subtitle, search text
row() {
  printf '%s\tglyph:%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" "$5"
}

list() {
  row lock lock "Lock" "hyprlock" "lock screen"
  row suspend sleep "Suspend" "sleep to RAM (s2idle)" "suspend sleep standby"
  [[ "$(can Hibernate)" == yes ]] &&
    row hibernate hibernate "Hibernate" "save to disk and power off" "hibernate disk"
  [[ "$(can HybridSleep)" == yes ]] &&
    row hybrid-sleep hibernate "Hybrid sleep" "save to disk, then suspend" "hybrid sleep"
  row logout logout "Log out" "quit niri" "logout log out exit quit niri session"
  row reboot reboot "Reboot" "restart the computer" "reboot restart"
  [[ "$(can RebootToFirmwareSetup)" == yes ]] &&
    row firmware firmware "Reboot to firmware" "UEFI / BIOS setup" "firmware uefi bios setup reboot"
  row poweroff power "Shut down" "power off" "shutdown shut down power off poweroff"
}

case "${1:-}" in
  list)
    list
    ;;
  run)
    case "${2:-}" in
      lock) hyprlock ;;
      suspend) systemctl suspend ;;
      hibernate) systemctl hibernate ;;
      hybrid-sleep) systemctl hybrid-sleep ;;
      logout) niri msg action quit --skip-confirmation ;;
      reboot) systemctl reboot ;;
      firmware) systemctl reboot --firmware-setup ;;
      poweroff) systemctl poweroff ;;
      *)
        echo "launcher-power: unknown action: ${2:-}" >&2
        exit 2
        ;;
    esac
    ;;
  *)
    echo "usage: launcher-power list | launcher-power run KEY" >&2
    exit 2
    ;;
esac
