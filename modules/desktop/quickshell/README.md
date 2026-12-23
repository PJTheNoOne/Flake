# Quickshell launcher and bar

A dmenu-style launcher and a status bar built on [Quickshell](https://quickshell.org)
(0.3.2) for niri. They replaced fuzzel and waybar.

```
modules/desktop/quickshell/
├── quickshell.nix            # installs qs + the helper scripts, links config/ into ~/.config/quickshell
├── shortcuts.nix             # your own Apps-tab entries (web apps, commands)
├── config/                   # QML, linked live: saving reloads it, no rebuild needed
│   ├── shell.qml             # entry point: lists every shell surface
│   ├── Bar.qml               # the status bar, shown in niri's overview (see "Bar" below)
│   ├── BarItem.qml           # one bar item: icon + text, inverted for emphasis
│   ├── Mixer.qml             # a mixer popup (output or input): devices, master and per-app levels
│   ├── VolumeSlider.qml      # one mixer row: icon, name, slider, level meter
│   ├── BarPopup.qml          # base for bar popups: layer-shell window, dithered backdrop, Esc
│   ├── BrightnessPopup.qml   # the brightness slider, and lock + screens off
│   ├── Tailscale.qml         # Tailscale state from the CLI (polled), and its commands
│   ├── TailscaleMenu.qml     # the Tailscale popup: connect, DNS, routes, exit node, more settings
│   ├── ReloadPopup.qml       # replaces Quickshell's reload popup with a themed one
│   ├── Notifications.qml     # notification server and popups (replaces mako)
│   ├── Niri.qml              # niri's workspaces, windows and overview state, from its event stream
│   ├── Launcher.qml          # the launcher window, tabs, keys, IPC
│   ├── ProviderJobs.qml      # one tab's list building and ranking
│   ├── ResultRow.qml         # one result row (icon, title, subtitle)
│   ├── CellText.qml          # text drawn one character per 9×16 cell
│   ├── DitherPanel.qml       # the backdrop: a panel whose edges dither out
│   └── Theme.qml             # colours, read live from the theme switcher
└── scripts/                  # become commands on PATH: edits need a rebuild
    ├── launcher-rank.sh      # fzf matching + fre "recently used" ordering
    ├── launcher-windows.sh   # Windows tab provider
    ├── launcher-files.sh     # Files tab provider
    ├── launcher-themes.sh    # Themes tab provider
    └── launcher-power.sh     # Power tab provider
```

## Opening it

| Key / command                                   | Does                                   |
| ----------------------------------------------- | -------------------------------------- |
| <kbd>Mod</kbd>+<kbd>D</kbd>                     | Open the **Apps** tab                  |
| <kbd>Mod</kbd>+<kbd>Shift</kbd>+<kbd>D</kbd>    | Open the **Windows** tab               |
| `theme-switch-menu`                             | Open the **Themes** tab (no key bound) |
| `qs ipc call launcher toggle power`             | Open the **Power** tab (no key bound)  |

A key opens its tab if the launcher is closed. If the launcher is open on another tab,
the key switches to its tab. If it's already on that tab, the key closes the launcher.

The launcher opens on the monitor niri has focused. The binds live in
`../niri/config.kdl`.

### Restarting it

`qs-restart` kills Quickshell and has niri start it again, as `spawn-at-startup` does, so it
doesn't depend on the terminal you ran it from. Use it when the shell is stuck or broken.
Quickshell reloads the config live as files change, so a `git switch` or rebase can catch it
half-changed and leave it broken even once the files are right again.

## Layout

The search bar sits at the exact centre of the screen and never moves. Results
fan out from it, alternating below and above, with the best match nearest the bar:

```
  #6
  #4
  #2
[ search…               Apps  Windows  Themes ]
  #1   ← selected when the list changes
  #3
  #5
```

Up to 6 results show on each side (12 in total). There's no scrolling: type more
to narrow the list. The tabs sit at the right end of the search bar; a `>` marks the one <kbd>Tab</kbd> goes to.

## Keys inside the launcher

| Key                                                                                   | Does                              |
| ------------------------------------------------------------------------------------- | --------------------------------- |
| typing                                                                                | Filter the list                   |
| <kbd>Enter</kbd>                                                                      | Pick the selected row             |
| <kbd>Shift</kbd>+<kbd>Enter</kbd>                                                     | On a "Run in shell" row: run it in the background and close |
| <kbd>Ctrl</kbd>+<kbd>Enter</kbd>                                                      | Run the search text as a shell command, from any tab (add <kbd>Shift</kbd> for background) |
| <kbd>Esc</kbd>                                                                        | Close                             |
| <kbd>↓</kbd> / <kbd>Ctrl</kbd>+<kbd>J</kbd> / <kbd>Ctrl</kbd>+<kbd>N</kbd>            | Select the row below on screen    |
| <kbd>↑</kbd> / <kbd>Ctrl</kbd>+<kbd>K</kbd> / <kbd>Ctrl</kbd>+<kbd>P</kbd>            | Select the row above on screen    |
| <kbd>Page Down</kbd> / <kbd>Page Up</kbd>                                             | Jump to the bottom / top row      |
| <kbd>Tab</kbd> / <kbd>Shift</kbd>+<kbd>Tab</kbd>                                      | Next / previous tab (keeps the search text) |
| mouse: hover / click                                                                  | Select / pick a row               |
| mouse: click a tab                                                                    | Switch to that tab                |
| mouse: click outside the box                                                          | Close                             |

Movement follows the screen, not the ranking. From #1, <kbd>↑</kbd> crosses the
bar to #2 and <kbd>↓</kbd> goes to #3. Movement stops at the top and bottom rows
rather than wrapping.

Normal text-field keys also work, such as <kbd>Ctrl</kbd>+<kbd>Backspace</kbd>
to delete a word and <kbd>Ctrl</kbd>+<kbd>A</kbd> to select all.

## Tabs

| Tab         | Lists                                  | Order with an empty search                             | Enter does                          |
| ----------- | -------------------------------------- | ------------------------------------------------------ | ----------------------------------- |
| **Apps**    | Installed apps (`.desktop` entries, hidden ones skipped) | Most-used first (recent use counts more), then A–Z | Launches it; terminal apps open in ghostty |
| **Windows** | niri's open windows, with app and workspace number | Most recently focused first; the window you're in is last | Focuses it                          |
| **Files**   | Files and folders under `~`, with type icons (see below) | Recently opened first, then the newest files in the common folders | Opens it in its default app (folders in Nautilus); <kbd>Shift</kbd>+<kbd>Enter</kbd> shows it selected in Nautilus |
| **Themes**  | Themes from `../theme-switcher/palettes.json`, shown as colour swatches | The current theme first | `theme-switch <theme>`              |
| **Power**   | Lock, Suspend, Log out, Reboot, Reboot to firmware, Shut down (see below) | That order | Does it at once, with no confirmation |

Because the window you're in is listed last, <kbd>Mod</kbd>+<kbd>Shift</kbd>+<kbd>D</kbd> then
<kbd>Enter</kbd> takes you back to the window you used before.

## Files tab

Reach it with <kbd>Tab</kbd> inside the launcher. There's no keybind; to add one, bind
`qs ipc call launcher toggle files` in `config.kdl`.

It searches everything under `~`, hidden files included, in three tiers:

1. **Common folders:** `Desktop`, `Documents`, `Downloads`, `Music`, `Pictures`, `Videos`
   and `nix` (the `common` list at the top of `scripts/launcher-files.sh`), newest first.
2. **The rest of `~`**, minus hidden and gitignored paths.
3. **Everything else:** hidden folders (`.config`, `.local`, `.var`, `.cache`…) and
   gitignored paths such as `node_modules`.

Matches are grouped by quality first: the **name** contains every word you typed, then
the **path** does, then fzf's letters-in-order matches. Within each group a lower tier
always comes first, so a weak match in Documents never beats a file actually named
what you typed. Files and folders you've opened from the launcher count as tier 0.

Building the list takes a few seconds (about 4 s for ~400,000 entries), so the tab
shows the last list straight away and rebuilds it in the background when it's more than
30 s old (`cachedListMaxAge` in `Launcher.qml`). Files created since then appear when the
rebuild finishes, which updates the results in place.

Icons are Nerd Font glyphs coloured from the theme: folder (blue), image (purple),
video and PDF (red), audio (green), archive (yellow), code (cyan), text and fonts
(foreground), documents (blue), spreadsheets (green), presentations and 3D models
(orange), anything else (muted). The extension → type table is `kind()` in
`scripts/launcher-files.sh`; the glyphs and colours are `glyphs` in `config/ResultRow.qml`.

## Power tab

| Row                | Runs                                   |
| ------------------ | -------------------------------------- |
| Lock               | `hyprlock`                             |
| Suspend            | `systemctl suspend` (hypridle locks first) |
| Hibernate          | `systemctl hibernate`                  |
| Hybrid sleep       | `systemctl hybrid-sleep`               |
| Log out            | `niri msg action quit --skip-confirmation` |
| Reboot             | `systemctl reboot`                     |
| Reboot to firmware | `systemctl reboot --firmware-setup`    |
| Shut down          | `systemctl poweroff`                   |

Hibernate, Hybrid sleep and Reboot to firmware are listed only when logind says the
machine can do them (`busctl call org.freedesktop.login1 … CanHibernate`). Hibernate
needs a swap partition or file at least as big as the RAM in use, plus
`boot.resumeDevice`, so it's hidden on a machine with no swap.

Power actions live on their own tab, not the Apps tab, so a mistyped search on the
Apps tab can never shut the machine down. There's no confirmation step.

## Shortcuts

Your own Apps-tab entries live in `shortcuts.nix`. Each one becomes an ordinary
`.desktop` file, so it gets fuzzy search, usage ranking and icons like any app.
Add one and rebuild; the launcher picks it up without a restart.

```nix
keychron-launcher = webApp {             # a website in its own Chromium window
  name = "Keychron Launcher";
  url = "https://launcher.keychron.com";
  keywords = [ "keyboard" "keymap" ];    # optional extra search words
};

btop = command {                         # any command line
  name = "btop";
  command = "btop";
  terminal = true;                       # run it in ghostty
};
```

Both take an optional `icon`: an icon-theme name, or an absolute path to a PNG or SVG.
Only the `hicolor` theme is installed, so generic names like `input-keyboard` won't
resolve. Without an icon, the launcher shows the name's first letter.

## Running shell commands

On the **Apps** tab, text that matches no app becomes a single **Run in shell**
row. Fuzzy matching finds *something* for most short words (`ls` matches lots of apps),
so you can also start the text with `>` to skip the app search: `> ls -la ~`.
<kbd>Ctrl</kbd>+<kbd>Enter</kbd> runs the text as a command from any tab.

- <kbd>Enter</kbd> runs it and keeps the launcher open. Its output (stdout and stderr,
  in order) replaces the results, under a header that shows `running…`, `done` or
  `exit N` in red. The output follows new lines as they arrive, scrolls, and can be
  selected with the mouse to copy. Press <kbd>Enter</kbd> again to rerun. Editing the
  text goes back to results.
- <kbd>Shift</kbd>+<kbd>Enter</kbd> runs it in the background with no output and closes
  the launcher. Use this for anything long-running or graphical.

Commands run as `$SHELL -c "<text>"` with Quickshell's environment (your session's PATH).
That's a non-interactive shell, so your aliases and shell functions aren't available.
A command run with <kbd>Enter</kbd> belongs to Quickshell. Running another command,
or a Quickshell reload (which happens when you save a QML file), stops it.
Commands run with <kbd>Shift</kbd>+<kbd>Enter</kbd> are independent. Only the last
100 000 characters of output are kept.

## Searching

Matching is done by `fzf --filter`, so fzf's search syntax works:

| Type        | Matches                                  |
| ----------- | ---------------------------------------- |
| `fire`      | fuzzy: letters in order (`ffx` finds Firefox) |
| `'fire`     | exactly the text `fire`                  |
| `^fi`       | starts with `fi`                         |
| `!steam`    | excludes rows containing `steam`         |
| `web code`  | both terms (any order)                   |
| `zen \| code` | either term                            |

What each tab searches:
- **Apps:** name, generic name (for example "Web Browser"), keywords and desktop ID.
- **Windows:** title and app ID.
- **Themes:** name, key and light/dark.

When rows match equally well, the Apps tab puts the ones you use more first.
Usage is stored by `fre` in `~/.local/state/quickshell-launcher/apps.json`.
Delete that file to reset it.

## Colours

The launcher follows the theme switcher with no extra step. `Theme.qml` reads
`~/.config/theme-switcher/palettes.json` and the active theme from
`~/.local/state/theme-switcher/current`. It re-reads both every time the launcher opens.

## Look

The launcher is laid out on the 9×16 character cell of IBM VGA text mode
(see `docs/rice-design.md`): every size and position is a whole number of cells
(`Theme.cellW`, `Theme.cellH`), and the bar snaps to the screen's cell grid. Its text is
in "PxPlus IBM VGA 9x16" (`Theme.cellFont`), from `ultimate-oldschool-pc-font-pack`.

- The search bar is a solid box, 3 cells tall, framed in CP437 double lines (`╔═╗ ║ ╚═╝`),
  in inverted colours (accent fill, dark text). The current tab sits before the `>`
  prompt in normal colours; the other tabs are `[Label]` at the right end, with `>` before the one <kbd>Tab</kbd> goes to.
- Results sit on one backdrop behind the bar and all the results: the theme's background
  colour at `backdropOpacity`. It reaches `backdropSpacer` solid cells past them on every
  side, then dithers out (4×4 Bayer, one step per cell) over `backdropFade` more cells.
  All three are near the top of `Launcher.qml`; the panel is `config/DitherPanel.qml`.
- Each result is one cell row: icon, title, then the subtitle right-justified, with one
  empty cell row between results. The selected result is inverted.

Like any QML edit, changes show the next time the launcher opens.

## Adding a tab

A tab is a **provider**: any command with two subcommands.

```
<command> list       print one row per item, tab-separated:
                     key <TAB> icon <TAB> title <TAB> subtitle <TAB> search-text
<command> run KEY    act on the picked row's key
```

The icon column can be:
- an icon-theme name, such as `firefox`
- an absolute path
- `appid:<id>`: the icon of the app with that ID's desktop entry
- `colors:#a,#b,#c,#d`: four colour swatches
- empty: the launcher shows the title's first letter instead

jq's `@tsv` is the easy way to produce rows. See `scripts/launcher-themes.sh`.

To add one:
1. Add `scripts/launcher-<name>.sh` and a matching `writeShellApplication` in `quickshell.nix`,
   then rebuild.
2. Add a line to `providers` at the top of `config/Launcher.qml`:
   `{ id: "<name>", label: "<Label>", command: "launcher-<name>" }`.
   Add `remember: true` to rank recently picked rows first, and `cached: true` if the
   list takes more than a moment to build (show the last list at once, rebuild it in
   the background).
3. Optionally bind a key in `config.kdl`:
   `spawn "qs" "ipc" "call" "launcher" "toggle" "<name>";`

Each tab gets its own list and ranking processes (`ProviderJobs.qml`), so a slow tab
never holds up another: switching away from Files mid-rebuild doesn't delay the next tab.
A tab's results are only shown while you're on it.

Apps is the only tab that isn't a script. It's listed from Quickshell's own
`DesktopEntries` index, which already parses `.desktop` files and knows how to launch them.

## IPC

```sh
qs ipc call launcher toggle <tab>   # what the keybinds use
qs ipc call launcher open <tab>     # open (or switch), never close
qs ipc call launcher close
qs ipc show                         # list everything callable
```

`<tab>` is a provider `id`: `apps`, `windows`, `files`, `themes` or `power`.

## Bar

A status bar one cell row tall across the top of every screen. It's hidden while you work
and appears:

- while niri's overview is open (tap <kbd>Super</kbd> or <kbd>Alt</kbd>+<kbd>Tab</kbd>), on top
  of the zoomed-out workspaces
- while the launcher is open
- when the pointer touches the top edge of a screen, on that screen, until the pointer leaves
  the bar (`hoverLinger` in `Bar.qml`, 400 ms)

It reserves no space, so windows keep the full screen. The bar's windows stay mapped all the
time and only their contents fade out, so it shows instantly. While hidden, each window takes
input only in its top pixel row. That row is what notices the pointer, and it means a click
on the very top pixel of a window goes to the bar, not the window.

```
☕  1 ic ic  [2 ic]  [3]  Window title   Tue 22/12 Dec  14:05   ic ic  bri  vol  mic  net  ts  bt  ic9 56° 34ic
keep-awake, workspaces    active window   clock (centred)        tray   status
```

- **Coffee cup** (far left): click to keep the machine awake. It's yellow while on. This
  holds a logind idle inhibitor (`systemd-inhibit`), which stops hypridle's lock and suspend.
  It stays on while the bar is hidden, until you click it again or Quickshell reloads.
- **Workspaces** on that screen, each with an icon per open window in layout order (columns
  left to right, floating windows last). The active one is inverted, the others are
  `[n ic ic]`, muted when empty and red when urgent. Click a workspace to go to it, or a
  window icon to focus that window. A window with no icon shows its app ID's first letter.
- **Window title**: that screen's active window, between the workspaces and the clock.
- **Clock**: weekday, day/month, month name and time (`Wed 23/12 Dec  14:05`), centred on the
  screen and inverted as the bar's main element.
- **Tray** icons: click, right-click for the menu, middle-click, scroll.
- **Brightness** (only with a backlight): scroll to change, click for a slider
  (`config/BrightnessPopup.qml`), right-click to lock (hyprlock) and turn the screens off.
  niri turns them back on at the next key press or pointer movement.
- **Volume / mic**: scroll to change, right-click to mute, click for its mixer (below).
- **Network**: Wi-Fi name, or an ethernet icon. It's red with `offline` when nothing is
  connected. Click for `nmtui`.
- **Tailscale** (only while tailscaled runs): the exit node's name while traffic goes through
  one. Muted while down, red when it needs a login. Click for its menu (below), right-click
  for `tailscale up` / `down`.
- **Bluetooth**: the number of connected devices. Click for `bluetui`, right-click to turn
  the adapter on or off.
- **CPU, temperature, memory**: one block (`ic9 56° 34ic`): CPU % after its icon, the
  temperature in the middle, memory % before its icon. Sampled every 2 s, all the time, so
  they're current when the bar shows. Memory turns red at 90 %, temperature at 80 °, each on
  its own. Click for `btop`.
- **Long names** (the Wi-Fi network, the Tailscale exit node) drop to their icons on a screen
  where the status items would come within 2 cells of the clock. `qs ipc call bar names
  auto|full|short` switches between that (`auto`, the default), always and never.
- **Battery** (only with one): orange at 30 %, red at 15 %, unless charging.

It follows `docs/rice-design.md` like the launcher: one backdrop in the theme's background
colour with a solid spacer cell, then a dither over 3 cells (only the bottom fade is on screen),
emphasis by inverted colours, and every item on the 9×16 grid.

### Mixers

Click the volume item for the output mixer, or the mic item for the input mixer. Each opens
under its own item (`config/Mixer.qml`) and closes on <kbd>Esc</kbd>, a click outside it, or
another click on the item. Right-click either item to mute or unmute the default output or
input without opening anything.

A mixer is a layer-shell window (Overlay, exclusive keyboard), not an xdg popup. niri cancels
a popup's grab whenever another layer surface maps, such as a notification or the screenshot
UI. That left the old popup on screen with no way to close it. "Click outside" is now a
transparent window covering the screen below the bar row (namespace `quickshell-mixer-catcher`),
shown only while a mixer is open.

```
Output ─────────────────────────────          Input ──────────────────────────────
 Ryzen HD Audio Controller   ← default         Wireless MICRO   ← default
 Navi 31 HDMI/DP Audio       ← click to pick   Webcam C260
 ic Speakers  [■■■■■■■■·······]  50%           ic Microphone [■■■■■■■■■■■■■■] 100%
Apps ───────────────────────────────          Apps recording ─────────────────────
 ic Spotify   [■■■■■■■■■■■■■■■] 100%           (apps using the mic)
```

- Pick a device to make it the default output or input. New streams go to it.
- Each slider row (`config/VolumeSlider.qml`): click or drag the track to set the level,
  scroll anywhere on the row (2 % a notch), click the icon or name to mute. The track fills
  whole cells. While sound plays, a green level meter runs along its bottom 2 pixel rows.
  Meters run only while the mixer is open, and apps that don't label their audio channels
  (Spotify) get none: Quickshell's meter logs an error per audio buffer for those.
- Everything comes from Quickshell's Pipewire service (`Quickshell.Services.Pipewire`): the
  device and stream lists, default devices, volume, mute and the level meters
  (`PwNodePeakMonitor`). The QML only draws it, so no mixer app is needed.

```sh
qs ipc call bar toggle   # keep it on screen outside the overview / let it hide again
qs ipc call bar show
qs ipc call bar hide
qs ipc call bar mixer output   # open/close the output mixer on the focused screen
qs ipc call bar mixer input    # ... the input mixer (bind either to a key if you like)
```

Workspaces, windows and the overview state come from `niri msg --json event-stream`
(`config/Niri.qml`), so nothing polls niri.


### Tailscale menu

Click the Tailscale item for its menu (`config/TailscaleMenu.qml`), a popup like the mixers.
It closes the same ways. `qs ipc call bar tailscale` (or `bar mixer tailscale`) opens it on
the focused screen; `bar mixer brightness` opens the brightness slider.

```
Tailscale ────────────────────────────────
 [■] Connected             100.118.185.44   ← click: up / down
 [■] Use Tailscale DNS           MagicDNS
 [■] Accept routes                subnets
Exit node ────────────────────────────────
 None
 Auto                         best online
 shulker                     (inverted: in use)
 bookshelf                        offline
 [ ] Allow LAN access      with exit node
► More settings ──────────────────────────   ← click to expand
```

- **More settings** has every other `tailscale set` setting: SSH server, shields up,
  advertise exit node and routes, SNAT, stateful filtering, app connector, web client,
  auto-update, update check, posture reporting, netfilter mode, hostname, operator,
  nickname and the relay server. Text boxes apply on <kbd>Enter</kbd> and go back on
  <kbd>Esc</kbd>. A menu taller than the screen scrolls, 2 rows a wheel notch.
- State comes from `tailscale status --json` and `tailscale debug prefs`, polled every 5 s
  and after each change (`config/Tailscale.qml`). Settings show the saved prefs, so they
  can be changed while disconnected too.
- Changes run `tailscale set`, `up` and `down` one at a time. That works without sudo
  because this user is tailscaled's operator. If you change **Operator** to someone else,
  the menu can no longer change anything. A failed command's first line shows in red under
  the first row.
- With a login needed, the first row opens the login URL in the browser.

## Notifications

`config/Notifications.qml` makes Quickshell the notification server
(`org.freedesktop.Notifications`), replacing mako. Up to 5 popups stack in the
top-right corner of the focused screen, newest first, on one dithered backdrop.
Each has an inverted header (icon, app name, time; red when critical), then the
summary, the body, an image, and the app's extra actions as `[Text]`.

- Images: the notification's image, or its app icon when that icon is a file. niri
  sends its screenshot that way, so "Screenshot captured" shows the screenshot full width.
- Left-click runs the app's default action. If there isn't one, it focuses the app's
  window through niri, matching the desktop entry or app name against window app IDs.
  If there's no window but there is an image file, it opens the file (niri screenshots).
- Right-click dismisses. Hovering pauses the timeout (the app's, else 6 s).
  Critical notifications stay until they're dismissed.

Test one with `gdbus call --session --dest org.freedesktop.Notifications --object-path
/org/freedesktop/Notifications --method org.freedesktop.Notifications.Notify app 0 "" Summary Body '[]' '{}' 5000`.

## Running and debugging

- niri starts `qs` at login (`spawn-at-startup` in `config.kdl`). To start it by hand:
  `niri msg action spawn -- qs`.
- QML edits under `config/` apply as soon as you save. Each reload shows a framed box in the
  top-right corner (`config/ReloadPopup.qml`): "Quickshell reloaded" for 1.5 s, or a red
  "Reload failed" with the error, which stays until clicked. A failed reload keeps the old
  config running. Editors that save by replacing the file can stop Quickshell noticing
  later saves; restart it (`qs kill`, then `niri msg action spawn -- qs`) if edits stop applying.
- Script and `.nix` edits need `nixos-rebuild switch`.
- To run a copy from the repo for testing: `qs -p ~/nix/modules/desktop/quickshell/config`.
- Logs: `qs log`. Running instances: `qs list`. Stop it: `qs kill`.
- If a key does nothing, `qs` probably isn't running. Check with `qs list`.
- Each tab's current list is in `$XDG_RUNTIME_DIR/quickshell-launcher/<tab>.tsv`.
  You can test ranking by hand:
  `launcher-rank filter $XDG_RUNTIME_DIR/quickshell-launcher/apps.tsv fire ""`.

## Known limits

- Only the top 12 results are shown (6 per side), with no scrolling.
- No highlighting of the matched letters (`fzf --filter` doesn't report match positions).
- The Windows and Themes tabs don't remember usage. Their natural order is more useful.
- An app's extra actions (such as "New Private Window") aren't listed.
