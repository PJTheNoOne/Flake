# Fuzzel app launcher and a fuzzel-based window switcher.
# (Fuzzel's colours come from theme-switcher/theme-switcher.nix.)
{ pkgs, ... }:
{
  home-manager.users.pj = {
    programs.fuzzel = {
      enable = true;
    };

    home.packages = with pkgs; [
      # Fuzzel window switcher: search open windows and focus the selected one
      (writeShellApplication {
        name = "niri-window-switch";
        runtimeInputs = [ fuzzel jq ];
        inheritPath = true; # use the session's niri binary
        text = ''
          windows="$(niri msg -j windows)"

          # Each entry: "app_id: title", with the app_id as the fuzzel icon
          if ! index="$(
            jq -r '.[] | "\(.app_id // "unknown"): \(.title // "")\u0000icon\u001f\(.app_id // "")"' <<<"$windows" |
              fuzzel --dmenu --index --prompt="Window: "
          )"; then
            exit 0
          fi

          [[ -z "$index" || "$index" -lt 0 ]] && exit 0

          id="$(jq -r --argjson i "$index" '.[$i].id' <<<"$windows")"
          niri msg action focus-window --id "$id"
        '';
      })
    ];
  };
}
