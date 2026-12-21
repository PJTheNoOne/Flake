# tf2vr-steam: start Titanfall 2 VR (CircuitLord's mod, installed by tf2vr-linux)
# from Steam's own Play button, inside Steam's Proton runtime.
#
# Steam launch options for Titanfall 2:
#   /run/current-system/sw/bin/tf2vr-steam %command%
#
# Why: started outside Steam (tf2vr / steam-run), the EA app can't read its
# stored login and its sign-in window stays black. Started by Steam it signs in
# by itself. But Steam's command hands the game to the EA app
# (steam2ea://launchgame/...), which starts the flat game; and the VR launcher
# (Northstar) hangs at "LSX: connect()" if it has to start the EA app itself.
# So: swap the steam2ea:// argument for a batch file that starts the EA app,
# waits until it has signed in, then starts Titanfall2VRLauncher.exe.

state="$HOME/.local/state/tf2vr"
mkdir -p "$state"
printf '%s\n' "$@" > "$state/steam-command.txt"

game="${STEAM_COMPAT_INSTALL_PATH:-$HOME/.local/share/Steam/steamapps/common/Titanfall2}"
compat="${STEAM_COMPAT_DATA_PATH:-$HOME/.local/share/Steam/steamapps/compatdata/1237970}"
ea_data="$compat/pfx/drive_c/ProgramData/EA Desktop"
ea_log="$ea_data/Logs/EADesktop.log"
ready="$state/ea-ready"
bat="$state/tf2vr-steam.bat"

# Windows path of a file under /, through Wine's Z: drive
win() { printf 'Z:%s' "${1//\//\\}"; }

# Swap Steam's steam2ea:// handoff for the batch file
args=()
swapped=0
for a in "$@"; do
  case "$a" in
    steam2ea:*) args+=("$bat"); swapped=1 ;;
    *) args+=("$a") ;;
  esac
done
if [ "$swapped" = 0 ]; then
  echo "tf2vr-steam: no steam2ea:// argument in Steam's command, starting it unchanged" >&2
  exec "$@"
fi

# The VR launcher's arguments: TF2VR/tools/launch.json "arguments" + "vrArguments"
vr_args=(
  -profile=TF2VR -novid -nominidumps -windowed -w 1280 -h 720
  +ns_has_agreed_to_send_token 2 +ns_masterserver_hostname http://127.0.0.1:9
  +ns_report_server_to_masterserver 0 +sp_not_focus_pause 0 +not_focus_sleep 0
  +sound_without_focus 1
  +hud_setting_adsDof 0 +dof_enable 0 +mat_letterbox_aspect_threshold 0
  +dvs_enable 0 +mat_viewportscale 1 +mat_vsync_mode 0 +fps_max 0
  +fps_max_use_refresh 0
)

# Batch file Proton runs in place of the EA handoff (CRLF line endings)
{
  printf '%s\r\n' \
    '@echo off' \
    'tasklist | findstr /i EADesktop.exe >nul && goto run' \
    'echo Starting the EA app...' \
    'start "" "C:\Program Files\Electronic Arts\EA Desktop\EA Desktop\EADesktop.exe"' \
    'echo Waiting for the EA app to sign in...' \
    ':wait' \
    "if exist \"$(win "$ready")\" goto run" \
    'ping -n 2 127.0.0.1 >nul' \
    'goto wait' \
    ':run' \
    'echo Starting Titanfall 2 VR...' \
    "\"$(win "$game/Titanfall2VRLauncher.exe")\" ${vr_args[*]}"
} > "$bat"

# Signal the batch file once the EA app logs a sign-in from this launch on
# (or after 3 minutes, so the game still starts and says what's wrong).
rm -f "$ready"
# A stale file makes the EA app sign in late; the tf2vr launcher removes it too.
rm -f "$ea_data/backgroundservice.ini"
start=$(stat -c %s "$ea_log" 2>/dev/null || echo 0)
(
  for _ in $(seq 1 180); do
    size=$(stat -c %s "$ea_log" 2>/dev/null || echo 0)
    [ "$size" -lt "$start" ] && start=0  # log was rotated
    if tail -c +$((start + 1)) "$ea_log" 2>/dev/null | grep -q onAuthSuccessUpdated; then
      break
    fi
    sleep 1
  done
  touch "$ready"
) &

export TF2VR_OPENXR=1
export ContentId=Origin.OFR.50.0001456
# home-manager's ~/.config/openxr/1/active_runtime.json links into /nix/store,
# which Steam's runtime container may not see; point at SteamVR's own file.
export XR_RUNTIME_JSON="$HOME/.local/share/Steam/steamapps/common/SteamVR/steamxr_linux64.json"

exec "${args[@]}"
