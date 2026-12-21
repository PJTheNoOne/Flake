# Quickshell launcher

A dmenu-style launcher built on [Quickshell](https://quickshell.org) (0.3.2) for niri.
It replaced fuzzel. It's the first piece of a full Quickshell desktop shell.

```
modules/desktop/quickshell/
├── quickshell.nix            # installs qs + the helper scripts, links config/ into ~/.config/quickshell
├── config/                   # QML, linked live: saving reloads it, no rebuild needed
│   ├── shell.qml             # entry point: lists every shell surface
│   ├── Launcher.qml          # the launcher window, tabs, keys, IPC
│   └── Theme.qml             # colours, read live from the theme switcher
└── scripts/                  # become commands on PATH: edits need a rebuild
    ├── launcher-rank.sh      # fzf matching + fre "recently used" ordering
    ├── launcher-windows.sh   # Windows tab provider
    └── launcher-themes.sh    # Themes tab provider
```

## Opening it

| Key / command                                   | Does                                   |
| ----------------------------------------------- | -------------------------------------- |
| <kbd>Mod</kbd>+<kbd>D</kbd>                     | Open the **Apps** tab                  |
| <kbd>Mod</kbd>+<kbd>Shift</kbd>+<kbd>D</kbd>    | Open the **Windows** tab               |
| `theme-switch-menu`                             | Open the **Themes** tab (no key bound) |

A key opens its tab if the launcher is closed. If the launcher is open on another tab,
the key switches to its tab. If it's already on that tab, the key closes the launcher.

The launcher opens on the monitor niri has focused. The binds live in
`../niri/config.kdl`.

## Keys inside the launcher

| Key                                                                                   | Does                              |
| ------------------------------------------------------------------------------------- | --------------------------------- |
| typing                                                                                | Filter the list                   |
| <kbd>Enter</kbd>                                                                      | Pick the selected row             |
| <kbd>Esc</kbd>                                                                        | Close                             |
| <kbd>↓</kbd> / <kbd>Ctrl</kbd>+<kbd>J</kbd> / <kbd>Ctrl</kbd>+<kbd>N</kbd>            | Next row (wraps around)           |
| <kbd>↑</kbd> / <kbd>Ctrl</kbd>+<kbd>K</kbd> / <kbd>Ctrl</kbd>+<kbd>P</kbd>            | Previous row (wraps around)       |
| <kbd>Page Down</kbd> / <kbd>Page Up</kbd>                                             | Jump 8 rows                       |
| <kbd>Tab</kbd> / <kbd>Shift</kbd>+<kbd>Tab</kbd>                                      | Next / previous tab (keeps the search text) |
| mouse: hover / click                                                                  | Select / pick a row               |
| mouse: click a tab                                                                    | Switch to that tab                |
| mouse: click outside the box                                                          | Close                             |

Normal text-field keys also work, such as <kbd>Ctrl</kbd>+<kbd>Backspace</kbd>
to delete a word and <kbd>Ctrl</kbd>+<kbd>A</kbd> to select all.

## Tabs

| Tab         | Lists                                  | Order with an empty search                             | Enter does                          |
| ----------- | -------------------------------------- | ------------------------------------------------------ | ----------------------------------- |
| **Apps**    | Installed apps (`.desktop` entries, hidden ones skipped) | Most-used first (recent use counts more), then A–Z | Launches it; terminal apps open in ghostty |
| **Windows** | niri's open windows, with app and workspace number | Most recently focused first; the window you're in is last | Focuses it                          |
| **Themes**  | Themes from `../theme-switcher/palettes.json`, shown as colour swatches | The current theme first | `theme-switch <theme>`              |

Because the window you're in is listed last, <kbd>Mod</kbd>+<kbd>Shift</kbd>+<kbd>D</kbd> then
<kbd>Enter</kbd> takes you back to the window you used before.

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
The font is Protomolecule, the same as waybar.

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
   Add `remember: true` to rank recently picked rows first.
3. Optionally bind a key in `config.kdl`:
   `spawn "qs" "ipc" "call" "launcher" "toggle" "<name>";`

Apps is the only tab that isn't a script. It's listed from Quickshell's own
`DesktopEntries` index, which already parses `.desktop` files and knows how to launch them.

## IPC

```sh
qs ipc call launcher toggle <tab>   # what the keybinds use
qs ipc call launcher open <tab>     # open (or switch), never close
qs ipc call launcher close
qs ipc show                         # list everything callable
```

`<tab>` is a provider `id`: `apps`, `windows` or `themes`.

## Running and debugging

- niri starts `qs` at login (`spawn-at-startup` in `config.kdl`). To start it by hand:
  `niri msg action spawn -- qs`.
- QML edits under `config/` apply as soon as you save. Script and `.nix` edits need
  `nixos-rebuild switch`.
- To run a copy from the repo for testing: `qs -p ~/nix/modules/desktop/quickshell/config`.
- Logs: `qs log`. Running instances: `qs list`. Stop it: `qs kill`.
- If a key does nothing, `qs` probably isn't running. Check with `qs list`.
- Each tab's current list is in `$XDG_RUNTIME_DIR/quickshell-launcher/<tab>.tsv`.
  You can test ranking by hand:
  `launcher-rank filter $XDG_RUNTIME_DIR/quickshell-launcher/apps.tsv fire ""`.

## Known limits

- No highlighting of the matched letters (`fzf --filter` doesn't report match positions).
- The Windows and Themes tabs don't remember usage. Their natural order is more useful.
- An app's extra actions (such as "New Private Window") aren't listed.
