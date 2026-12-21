# launcher-windows: launcher provider for niri's open windows.
#
#   launcher-windows list      one TSV row per window, most recently focused
#                              first and the focused window last, so the top
#                              row is "the window you were just in"
#   launcher-windows run ID    focus window ID

case "${1:-}" in
  list)
    workspaces="$(niri msg --json workspaces)"
    niri msg --json windows |
      jq -r --argjson workspaces "$workspaces" '
        ($workspaces | map({ key: (.id | tostring), value: .idx }) | from_entries) as $ws_idx
        | sort_by(.is_focused, -((.focus_timestamp.secs // 0) + (.focus_timestamp.nanos // 0) / 1e9))
        | .[]
        | (.app_id // "") as $app
        | (.title // "") as $title
        | [
            (.id | tostring),
            "appid:" + $app,
            (if $title == "" then $app else $title end),
            $app + " · workspace " + ($ws_idx[.workspace_id | tostring] // "?" | tostring),
            $title + " " + $app
          ]
        | @tsv
      '
    ;;
  run)
    niri msg action focus-window --id "$2"
    ;;
  *)
    echo "usage: launcher-windows list | launcher-windows run ID" >&2
    exit 2
    ;;
esac
