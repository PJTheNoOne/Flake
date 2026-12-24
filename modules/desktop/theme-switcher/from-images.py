"""theme-from-images: a theme-switcher theme for each image in themes/.

    theme-from-images            every image in themes/
    theme-from-images FILE...    just these (paths, or names inside themes/)
    theme-from-images --dry-run  print the themes instead of saving them

ImageMagick quantizes each image to its 16 main colours (`magick -colors
16`, a histogram with pixel counts). The theme is built from those in
OKLCH (perceptual lightness, chroma, hue):

- mode: light if the image is light on average, otherwise dark;
- bg, bg1, bg2, fg, muted: the image's most common colour, its hue kept and
  its chroma toned down, at fixed lightness steps, so text always reads;
- accent: the image's most colourful common colour, brought to a readable
  lightness, but never close to red (the bar inverts with the accent for
  emphasis and with red for alerts);
- red, orange, yellow, green, cyan, blue, purple: each stays near its usual
  hue (alerts must still look red), but takes the hue and chroma of an image
  colour close to it, or the image's typical chroma if there is none;
- ansi: the 16 terminal colours, from the above;
- wallpaper: the image, which theme-switch sets with awww.

Themes are saved in palettes.json under the image's file name ("Ember
Ridge.png" -> "ember-ridge"), with "source" naming the image. Running it
again replaces those, and drops ones whose image is gone. Hand-made themes
(no "source") are never touched: an image with the same key is skipped.
"""

import json
import math
import re
import subprocess
import sys
from pathlib import Path

DIR = Path(__file__).resolve().parent
THEMES_DIR = DIR / "themes"
PALETTES = DIR / "palettes.json"
IMAGE_TYPES = {".png", ".jpg", ".jpeg", ".webp", ".bmp", ".gif", ".tif", ".tiff"}

# OKLCH hue (degrees) each named colour stays near, and how far it may move
# toward an image colour.
HUES = {
    "red": 25, "orange": 55, "yellow": 95, "green": 145,
    "cyan": 200, "blue": 255, "purple": 310,
}
HUE_PULL = 15  # at most this many degrees toward the image's hue
HUE_MATCH = 25  # image colours this close to a hue count as that colour
ACCENT_FROM_RED = 35  # the accent's hue stays at least this far from red's

# ---- colour maths: sRGB <-> OKLab <-> OKLCH ---------------------------------


def srgb_to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def linear_to_srgb(c):
    return 12.92 * c if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055


def hex_to_oklch(hex_colour):
    r, g, b = (srgb_to_linear(int(hex_colour[i:i + 2], 16) / 255) for i in (1, 3, 5))
    l = math.copysign(abs(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b) ** (1 / 3), 1)
    m = (0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b) ** (1 / 3)
    s = (0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b) ** (1 / 3)
    L = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s
    a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
    bb = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
    return L, math.hypot(a, bb), math.degrees(math.atan2(bb, a)) % 360


def oklch_to_linear_rgb(L, C, h):
    a, b = C * math.cos(math.radians(h)), C * math.sin(math.radians(h))
    l = (L + 0.3963377774 * a + 0.2158037573 * b) ** 3
    m = (L - 0.1055613458 * a - 0.0638541728 * b) ** 3
    s = (L - 0.0894841775 * a - 1.2914855480 * b) ** 3
    return (
        4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
        -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
        -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s,
    )


def oklch_to_hex(L, C, h):
    """The colour as #rrggbb, with chroma reduced until it fits in sRGB."""
    L = min(max(L, 0.0), 1.0)
    lo, hi = 0.0, C
    rgb = oklch_to_linear_rgb(L, 0, h)
    if all(-1e-6 <= c <= 1 + 1e-6 for c in oklch_to_linear_rgb(L, C, h)):
        rgb = oklch_to_linear_rgb(L, C, h)
    else:
        for _ in range(24):  # bisect the largest chroma that fits
            mid = (lo + hi) / 2
            test = oklch_to_linear_rgb(L, mid, h)
            if all(-1e-6 <= c <= 1 + 1e-6 for c in test):
                lo, rgb = mid, test
            else:
                hi = mid
    return "#" + "".join(f"{round(min(max(linear_to_srgb(max(c, 0)), 0), 1) * 255):02x}" for c in rgb)


def hue_distance(a, b):
    return abs((a - b + 180) % 360 - 180)


def clamp(x, lo, hi):
    return min(max(x, lo), hi)


# ---- palette extraction -----------------------------------------------------


def extract(path, n=16):
    """[(share of pixels, L, C, h)] for the image's n main colours."""
    out = subprocess.run(
        ["magick", str(path), "-alpha", "off", "-resize", "256x256>",
         "-colors", str(n), "-format", "%c", "histogram:info:-"],
        capture_output=True, text=True, check=True,
    ).stdout
    colours = []
    for line in out.splitlines():
        m = re.match(r"\s*(\d+):.*?(#[0-9A-Fa-f]{6})", line)
        if m:
            colours.append((int(m.group(1)), m.group(2)))
    total = sum(count for count, _ in colours) or 1
    return [(count / total, *hex_to_oklch(hex_colour)) for count, hex_colour in colours]


# ---- theme building ---------------------------------------------------------


def build_theme(name, colours, wallpaper, source):
    mean_l = sum(w * L for w, L, _, _ in colours)
    dark = mean_l < 0.62
    chromatic = [c for c in colours if c[2] > 0.04]

    # Base: the most common colour's hue, toned down.
    _, _, base_c, base_h = max(colours, key=lambda c: c[0])
    tint = min(base_c, 0.035 if dark else 0.025)

    def base(L, C=tint):
        return oklch_to_hex(L, C, base_h)

    if dark:
        bg, bg1, bg2 = base(0.20), base(0.235), base(0.27)
        fg, muted = base(0.90, min(tint, 0.025)), base(0.56, min(tint + 0.01, 0.045))
        black, fg_dim, bright_black = base(0.17), base(0.80, min(tint, 0.025)), base(0.48)
    else:
        bg, bg1, bg2 = base(0.97), base(0.935), base(0.90)
        fg, muted = base(0.32, min(tint, 0.03)), base(0.58, min(tint + 0.01, 0.045))
        black, fg_dim, bright_black = base(0.40), base(0.82), base(0.52)

    # Typical chroma of the image's colourful parts, for hues it lacks.
    chromas = sorted(c[2] for c in chromatic)
    typical = chromas[len(chromas) // 2] if chromas else 0.06
    hue_l = 0.74 if dark else 0.55

    named = {}
    for key, target in HUES.items():
        near = [c for c in chromatic if hue_distance(c[3], target) <= HUE_MATCH]
        if near:
            _, _, c_img, h_img = max(near, key=lambda c: c[0] * c[2])
            offset = (h_img - target + 180) % 360 - 180
            h = (target + clamp(offset, -HUE_PULL, HUE_PULL)) % 360
            C = clamp(c_img, 0.08, 0.17)
        else:
            h, C = target, clamp(typical, 0.07, 0.14)
        L = hue_l + (0.08 if key == "yellow" and dark else 0)  # yellow reads dim otherwise
        named[key] = (L, C, h)

    # Accent: the most colourful common colour that isn't red, since the bar
    # inverts with the accent for emphasis and with red for alerts.
    candidates = [c for c in chromatic if hue_distance(c[3], named["red"][2]) > ACCENT_FROM_RED]
    if candidates:
        _, _, c_acc, h_acc = max(candidates, key=lambda c: c[2] * math.sqrt(c[0]))
        accent_lch = (0.72 if dark else 0.55, clamp(c_acc, 0.10, 0.18), h_acc)
    else:
        accent_lch = named["blue"]

    hexes = {key: oklch_to_hex(*lch) for key, lch in named.items()}

    def bright(lch):
        L, C, h = lch
        return oklch_to_hex(L + (0.06 if dark else -0.06), C + 0.01, h)

    ansi = [
        black, hexes["red"], hexes["green"], hexes["yellow"],
        hexes["blue"], hexes["purple"], hexes["cyan"], fg_dim,
        bright_black, bright(named["red"]), bright(named["green"]), bright(named["yellow"]),
        bright(named["blue"]), bright(named["purple"]), bright(named["cyan"]), fg,
    ]

    return {
        "name": name,
        "mode": "dark" if dark else "light",
        "bg": bg, "bg1": bg1, "bg2": bg2, "fg": fg, "muted": muted,
        **hexes,
        "accent": oklch_to_hex(*accent_lch),
        "wallpaper": wallpaper,
        "source": source,
        "ansi": ansi,
    }


# ---- palettes.json, in its hand-written layout ------------------------------


def format_palettes(data):
    """palettes.json as it's laid out by hand: one key per line, a blank
    line between themes, the ansi list four colours a line."""
    lines = ["{", '  "themes": {']
    themes = list(data["themes"].items())
    for i, (key, theme) in enumerate(themes):
        lines.append(f"    {json.dumps(key)}: {{")
        items = list(theme.items())
        for j, (field, value) in enumerate(items):
            comma = "," if j < len(items) - 1 else ""
            if isinstance(value, list):
                lines.append(f"      {json.dumps(field)}: [")
                rows = [value[k:k + 4] for k in range(0, len(value), 4)]
                for r, row in enumerate(rows):
                    sep = "," if r < len(rows) - 1 else ""
                    lines.append("        " + ", ".join(json.dumps(v) for v in row) + sep)
                lines.append(f"      ]{comma}")
            else:
                lines.append(f"      {json.dumps(field)}: {json.dumps(value, ensure_ascii=False)}{comma}")
        lines.append("    }," if i < len(themes) - 1 else "    }")
        if i < len(themes) - 1:
            lines.append("")
    lines += ["  }", "}", ""]
    return "\n".join(lines)


def slug(stem):
    return re.sub(r"[^a-z0-9]+", "-", stem.lower()).strip("-")


def home_path(path):
    home = Path.home()
    try:
        return "~/" + str(path.relative_to(home))
    except ValueError:
        return str(path)


def main(argv):
    dry_run = "--dry-run" in argv
    args = [a for a in argv if a != "--dry-run"]
    if any(a in ("-h", "--help") for a in args):
        print(__doc__.strip())
        return 0

    if args:
        images = []
        for a in args:
            p = Path(a)
            if not p.exists():
                p = THEMES_DIR / a
            if not p.is_file():
                print(f"theme-from-images: no such image: {a}", file=sys.stderr)
                return 1
            images.append(p.resolve())
    else:
        images = sorted(p.resolve() for p in THEMES_DIR.iterdir()
                        if p.is_file() and p.suffix.lower() in IMAGE_TYPES) if THEMES_DIR.is_dir() else []
        if not images:
            print(f"theme-from-images: no images in {THEMES_DIR}", file=sys.stderr)
            return 1

    data = json.loads(PALETTES.read_text())
    themes = data["themes"]
    made = {}
    for image in images:
        key = slug(image.stem)
        if key in themes and "source" not in themes[key]:
            print(f"skipped {image.name}: \"{key}\" is a hand-made theme", file=sys.stderr)
            continue
        try:
            source = str(image.relative_to(DIR))
        except ValueError:
            source = str(image)
        name = " ".join(w.capitalize() for w in key.split("-"))
        made[key] = build_theme(name, extract(image), home_path(image), source)

    if dry_run:
        print(json.dumps(made, indent=2))
        return 0

    # Replace this run's themes in place (new ones go last). With no
    # arguments, also drop generated themes whose image is gone.
    for key, theme in made.items():
        themes[key] = theme
    if not args:
        for key in [k for k, t in themes.items() if "source" in t and k not in made]:
            if not (DIR / themes[key]["source"]).exists():
                del themes[key]
                print(f"removed {key}: its image is gone")

    tmp = PALETTES.with_suffix(".json.tmp")
    tmp.write_text(format_palettes(data))
    tmp.replace(PALETTES)  # atomic, so Quickshell never reads half a file
    for key, theme in made.items():
        print(f"{key}: {theme['mode']}, accent {theme['accent']}  (theme-switch {key})")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
