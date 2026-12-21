# launcher-themes: launcher provider for the theme switcher's palettes.
#
#   launcher-themes list       one TSV row per theme, the active theme first;
#                              the icon column is "colors:" plus four colours,
#                              which the launcher draws as swatches
#   launcher-themes run KEY    switch to theme KEY

palettes="${XDG_CONFIG_HOME:-"$HOME/.config"}/theme-switcher/palettes.json"
current_file="${XDG_STATE_HOME:-"$HOME/.local/state"}/theme-switcher/current"

case "${1:-}" in
  list)
    current="$(cat "$current_file" 2>/dev/null || true)"
    jq -r --arg current "$current" '
      .themes
      | to_entries
      | sort_by(.key != $current)
      | .[]
      | .key as $key
      | .value as $t
      | [
          $key,
          "colors:\($t.bg),\($t.accent),\($t.red),\($t.green)",
          $t.name,
          $key + " · " + $t.mode + (if $key == $current then " · current" else "" end),
          "\($t.name) \($key) \($t.mode)"
        ]
      | @tsv
    ' "$palettes"
    ;;
  run)
    theme-switch "$2"
    ;;
  *)
    echo "usage: launcher-themes list | launcher-themes run KEY" >&2
    exit 2
    ;;
esac
