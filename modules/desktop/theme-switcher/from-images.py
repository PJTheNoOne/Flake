"""theme-from-images: a theme-switcher theme for each image in themes/.

    theme-from-images            every image in themes/
    theme-from-images FILE...    just these (paths, or names inside themes/)
    theme-from-images --dry-run  print the themes instead of saving them
    theme-from-images --notify   also send a notification for each new theme
                                 (the watcher service uses this)
    theme-from-images --reconvert  remake the GIFs of videos in originals/
                                 (after changing the GIF limits below)

Animations and videos: the palette comes from 16 frames spread over the
clip. A video (MP4, WebM…, including the MP4s that GIF sites save with a
.gif name) is also turned into a real GIF, as awww shows images and
animated GIFs but not video. GIF is a poor format for video, so the GIF is
kept to GIF_MAX_FPS and GIF_MAX_WIDTH (awww decodes every frame of it).
Pixel art that was enlarged (each art pixel a 2×2, 3×3 or 4×4 block, common
in 1080p pixel-art videos) is saved at its real size instead: far smaller,
and awww's Nearest filter enlarges it again with no blur:
themes/NAME.gif, made with ffmpeg, and the video moves to themes/originals/.

Files are recognised by their content, not their name: one with no or the
wrong extension (a JPEG saved as "Watchers") gets the right one added.

ImageMagick quantizes each image to its 16 main colours (`magick -colors
16`, a histogram with pixel counts). The theme is built from those in
OKLCH (perceptual lightness, chroma, hue):

- two themes per image, NAME-dark and NAME-light;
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
Ridge.png" -> "ember-ridge-dark", "ember-ridge-light"), with "source" naming
the image. Running it
again replaces those, and drops ones whose image is gone. Hand-made themes
(no "source") are never touched: an image with the same key is skipped.
"""

import fcntl
import json
import math
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

DIR = Path(__file__).resolve().parent
THEMES_DIR = DIR / "themes"
PALETTES = DIR / "palettes.json"
ORIGINALS = THEMES_DIR / "originals"  # converted videos; not scanned
IMAGE_TYPES = {".png", ".jpg", ".jpeg", ".webp", ".bmp", ".gif", ".tif", ".tiff"}
VIDEO_TYPES = {".mp4", ".m4v", ".mov", ".webm", ".mkv"}
GIF_MAX_FPS = 15  # a 1080p clip at 30 fps made a 439 MB GIF
GIF_MAX_FPS_WIDE = 10  # clips wider than 1280 px: even fewer frames
GIF_MAX_WIDTH = 1920  # px; shrinking a clip is what blurs it, so only past this
PIXEL_ART_MAX_FPS = 30  # pixel art is saved at its real size, so it can keep more
# awww scales the wallpaper to the screen with Lanczos3 (smooth) by default.
# Pixel art, and anything smaller than this, gets "Nearest" instead, which
# keeps hard pixel edges.
SMOOTH_MIN_WIDTH = 1920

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


SAMPLE_FRAMES = 16  # frames of an animation or video the palette comes from


def frame_count(path):
    """Frames in the file's video stream: 1 for a still, 0 if unknown."""
    out = subprocess.run(
        ["ffprobe", "-v", "error", "-select_streams", "v:0", "-count_packets",
         "-show_entries", "stream=nb_read_packets", "-of", "csv=p=0", str(path)],
        stdin=subprocess.DEVNULL, capture_output=True, text=True,
    ).stdout.strip()
    return int(out) if out.isdigit() else 0


def extract(path, n=16):
    """[(share of pixels, L, C, h)] for the image's n main colours.

    A still image goes straight to ImageMagick. An animation (GIF, WebP) or
    a video goes through ffmpeg first, which decodes the frames properly
    (optimized GIFs store only what changed) and picks SAMPLE_FRAMES of them,
    evenly spaced, side by side in one small image: the palette then covers
    the whole clip, without decoding every frame at full size in memory."""
    frames = frame_count(path)
    with tempfile.TemporaryDirectory() as tmp:
        source = str(path)
        if frames > 1:
            step = math.ceil(frames / SAMPLE_FRAMES)
            tiles = math.ceil(frames / step)
            sheet = Path(tmp) / "frames.png"
            subprocess.run(
                ["ffmpeg", "-nostdin", "-v", "error", "-y", "-i", str(path), "-vf",
                 f"select=not(mod(n\\,{step})),scale=256:-2,tile={tiles}x1",
                 "-frames:v", "1", "-fps_mode", "passthrough", str(sheet)],
                stdin=subprocess.DEVNULL, capture_output=True, text=True, check=True,
            )
            source = str(sheet)
        out = subprocess.run(
            ["magick", source + "[0]", "-alpha", "off", "-resize", "256x256>",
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


def build_theme(name, colours, wallpaper, source, dark, wallpaper_filter=None):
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
    # Enough chroma for red to read as an alert (and the rest as their
    # colours) even from a muted image.
    min_c = 0.12

    named = {}
    for key, target in HUES.items():
        near = [c for c in chromatic if hue_distance(c[3], target) <= HUE_MATCH]
        if near:
            _, _, c_img, h_img = max(near, key=lambda c: c[0] * c[2])
            offset = (h_img - target + 180) % 360 - 180
            h = (target + clamp(offset, -HUE_PULL, HUE_PULL)) % 360
            C = clamp(c_img, min_c, 0.17)
        else:
            h, C = target, clamp(typical, min_c - 0.01, 0.14 if dark else 0.15)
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
        **({"wallpaperFilter": wallpaper_filter} if wallpaper_filter else {}),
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


def sniff(path):
    """The file's real type from its first bytes, as an extension
    (".jpg", ".mp4"…), or None if it's neither an image nor a video."""
    with open(path, "rb") as f:
        head = f.read(16)
    if head[:3] == b"\xff\xd8\xff":
        return ".jpg"
    if head[:8] == b"\x89PNG\r\n\x1a\n":
        return ".png"
    if head[:4] == b"GIF8":
        return ".gif"
    if head[:4] == b"RIFF" and head[8:12] == b"WEBP":
        return ".webp"
    if head[:2] == b"BM":
        return ".bmp"
    if head[:4] in (b"II*\x00", b"MM\x00*"):
        return ".tif"
    return video_kind(path)


def fix_extension(path):
    """Give the file the extension its content calls for, if it's an image
    or video without one (or with the wrong one). Videos are left alone:
    convert_video moves them anyway. Returns the (maybe new) path, or None
    if it isn't an image or video at all."""
    kind = sniff(path)
    if kind is None:
        return None
    right = {kind, {".jpg": ".jpeg", ".tif": ".tiff"}.get(kind, kind)}
    if kind in VIDEO_TYPES or path.suffix.lower() in right:
        return path
    # "photo.png" that's a JPEG -> "photo.jpg"; "Watchers" -> "Watchers.jpg"
    new = path.with_name((path.stem if path.suffix.lower() in IMAGE_TYPES else path.name) + kind)
    if new.exists():
        print(f"skipped {path.name}: it's a {kind[1:].upper()}, but {new.name} already exists", file=sys.stderr)
        return None
    path.rename(new)
    print(f"renamed {path.name} to {new.name}: that's what it is")
    return new


def video_kind(path):
    """".mp4"/".webm" if the file is really a video, whatever its name; else None."""
    with open(path, "rb") as f:
        head = f.read(12)
    if head[4:8] == b"ftyp":
        return ".mp4"
    if head[:4] == b"\x1aE\xdf\xa3":  # Matroska / WebM
        return ".webm"
    return path.suffix.lower() if path.suffix.lower() in VIDEO_TYPES else None


def first_frame(path, out):
    """A frame from the middle of `path` (any image, animation or video) as a PNG."""
    frames = frame_count(path)
    subprocess.run(
        ["ffmpeg", "-nostdin", "-v", "error", "-y", "-i", str(path),
         "-vf", f"select=eq(n\\,{max(0, frames // 2)})", "-frames:v", "1", "-fps_mode", "passthrough", str(out)],
        stdin=subprocess.DEVNULL, capture_output=True, check=True,
    )


def size_of(path):
    """(width, height) of the picture."""
    out = subprocess.run(
        ["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries",
         "stream=width,height", "-of", "csv=s=x:p=0", str(path)],
        stdin=subprocess.DEVNULL, capture_output=True, text=True, check=True,
    ).stdout.strip().splitlines()[0]
    w, h = out.split("x")
    return int(w), int(h)


def art_scale(path):
    """How many screen pixels wide each art pixel is: 4, 3 or 2 for pixel
    art drawn small and enlarged, else 1. A frame shrunk that many times
    with Nearest and enlarged again comes back almost unchanged (allowing
    for video compression noise), and much less so with the grid shifted by
    half a block: a smooth picture survives both about equally well, so
    that tells real blocks from mere smoothness."""
    with tempfile.TemporaryDirectory() as tmp:
        frame = Path(tmp) / "frame.png"
        try:
            first_frame(path, frame)
            w, h = size_of(frame)
        except subprocess.CalledProcessError:
            return 1
        def error(k, offset=0):
            cw, ch = (w - offset) // k * k, (h - offset) // k * k
            out = subprocess.run(
                ["magick", str(frame), "-crop", f"{cw}x{ch}+{offset}+{offset}", "+repage",
                 "(", "+clone", "-sample", f"{cw // k}x{ch // k}!", "-sample", f"{cw}x{ch}!", ")",
                 "-metric", "MAE", "-compare", "-format", "%[distortion]", "info:"],
                stdin=subprocess.DEVNULL, capture_output=True, text=True,
            ).stdout.strip()
            try:
                return float(out)
            except ValueError:
                return 1.0
        for k in (4, 3, 2):
            if min(w, h) < 64 * k:
                continue
            aligned = error(k)
            if aligned < 0.012 and aligned < 0.3 * error(k, k // 2):
                return k
    return 1


def make_gif(original, gif):
    """Make a GIF of the video `original` at `gif`, one 256-colour palette
    for the whole clip, no dithering (crisp pixel art, smaller files).
    Enlarged pixel art is shrunk back to its real size with Nearest, at up to
    PIXEL_ART_MAX_FPS; anything else is kept to GIF_MAX_FPS (GIF_MAX_FPS_WIDE
    past 1280 px wide) and only shrunk, smoothly, past GIF_MAX_WIDTH."""
    tmp = gif.with_name(f".{gif.stem}.converting.gif")  # hidden: not scanned
    scale = art_scale(original)
    if scale > 1:
        print(f"converting {original.name} (pixel art, {scale}× enlarged) to a GIF at its real size…", flush=True)
        resize = f"fps='min(source_fps,{PIXEL_ART_MAX_FPS})',scale=iw/{scale}:ih/{scale}:flags=neighbor,"
    else:
        print(f"converting {original.name} (a video) to a GIF…", flush=True)
        fps = GIF_MAX_FPS_WIDE if size_of(original)[0] > 1280 else GIF_MAX_FPS
        resize = (f"fps='min(source_fps,{fps})',"
                  f"scale='min(iw,{GIF_MAX_WIDTH})':-2:flags=lanczos,")
    filters = (resize +
               "split[a][b];[a]palettegen=stats_mode=diff[p];[b][p]paletteuse=dither=none:diff_mode=rectangle")
    try:
        subprocess.run(
            ["ffmpeg", "-nostdin", "-v", "error", "-y", "-i", str(original), "-vf", filters,
             "-loop", "0", str(tmp)],
            stdin=subprocess.DEVNULL, check=True,
        )
    except subprocess.CalledProcessError:
        tmp.unlink(missing_ok=True)
        raise
    tmp.replace(gif)
    size = gif.stat().st_size / 1e6
    if size > 50:
        print(f"warning: {gif.name} is {size:.0f} MB; awww will be slow to load it. "
              f"Lower GIF_MAX_FPS / GIF_MAX_WIDTH, or trim the video.", file=sys.stderr)
    return gif


def convert_video(path, kind):
    """Move the video to themes/originals/ and make themes/NAME.gif from it.
    Returns the GIF's path."""
    ORIGINALS.mkdir(exist_ok=True)
    original = ORIGINALS / (path.stem + kind)
    n = 2
    while original.exists():
        original = ORIGINALS / f"{path.stem}-{n}{kind}"
        n += 1
    path.rename(original)
    return make_gif(original, THEMES_DIR / (path.stem + ".gif"))


def notify(title, body):
    try:
        subprocess.run(["notify-send", "--app-name=Themes", title, body],
                       stdin=subprocess.DEVNULL, check=False)
    except FileNotFoundError:
        pass


def unreadable_reason(path, error):
    """Why ImageMagick couldn't read it."""
    lines = (error.stderr or "").strip().splitlines()
    return lines[0] if lines else f"magick exited with {error.returncode}"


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
    notify_new = "--notify" in argv
    reconvert = "--reconvert" in argv
    args = [a for a in argv if a not in ("--dry-run", "--notify", "--reconvert")]
    if any(a in ("-h", "--help") for a in args):
        print(__doc__.strip())
        return 0

    if reconvert and ORIGINALS.is_dir():
        for original in sorted(ORIGINALS.iterdir()):
            if original.is_file() and video_kind(original):
                make_gif(original, THEMES_DIR / (original.stem + ".gif"))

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
        files = sorted(p for p in THEMES_DIR.iterdir()
                       if p.is_file() and not p.name.startswith(".")) if THEMES_DIR.is_dir() else []
        images = []
        for p in files:
            if dry_run:
                if sniff(p):
                    images.append(p.resolve())
            else:
                fixed = fix_extension(p)
                if fixed:
                    images.append(fixed.resolve())
        if not images:
            print(f"theme-from-images: no images in {THEMES_DIR}", file=sys.stderr)
            return 1

    data = json.loads(PALETTES.read_text())
    themes = data["themes"]
    made = {}
    for image in images:
        kind = video_kind(image)
        if kind:
            if dry_run:
                print(f"skipped {image.name}: a video; a real run converts it to a GIF", file=sys.stderr)
                continue
            try:
                image = convert_video(image, kind)
            except (subprocess.CalledProcessError, FileNotFoundError) as e:
                print(f"skipped {image.name}: couldn't convert the video ({e})", file=sys.stderr)
                continue
        base_key = slug(image.stem)
        keys = {mode: f"{base_key}-{mode}" for mode in ("dark", "light")}
        taken = [k for k in keys.values() if k in themes and "source" not in themes[k]]
        if taken:
            print(f"skipped {image.name}: \"{taken[0]}\" is a hand-made theme", file=sys.stderr)
            continue
        try:
            source = str(image.relative_to(DIR))
        except ValueError:
            source = str(image)
        name = " ".join(w.capitalize() for w in base_key.split("-"))
        try:
            colours = extract(image)
        except subprocess.CalledProcessError as e:
            print(f"skipped {image.name}: {unreadable_reason(image, e)}", file=sys.stderr)
            continue
        # Nearest for pixel art or a picture smaller than the screen: awww's
        # default smoothing blurs both when it enlarges them.
        try:
            width = size_of(image)[0]
        except subprocess.CalledProcessError:
            width = SMOOTH_MIN_WIDTH
        pixel = width < SMOOTH_MIN_WIDTH or art_scale(image) > 1
        for mode, key in keys.items():
            made[key] = build_theme(f"{name} {mode.capitalize()}", colours, home_path(image), source,
                                    mode == "dark", "Nearest" if pixel else None)

    if dry_run:
        print(json.dumps(made, indent=2))
        return 0

    # Replace this run's themes in place (new ones go last). Drop generated
    # themes this run didn't make: their image is gone, or they're from an
    # older naming (e.g. one theme per image, before -dark/-light). An old
    # theme of an image made again maps to the new one in its mode, so the
    # active theme can follow.
    new = [key for key in made if key not in themes]
    made_sources = {t["source"] for t in made.values()}
    renamed = {}
    for key, theme in made.items():
        themes[key] = theme
    for key in [k for k, t in themes.items() if "source" in t and k not in made]:
        old = themes[key]
        if old["source"] in made_sources:
            renamed[key] = next(k for k, t in made.items()
                                if t["source"] == old["source"] and t["mode"] == old.get("mode"))
        elif args and (DIR / old["source"]).exists():
            continue  # an image this run wasn't asked about
        del themes[key]
        print(f"removed {key}" + (f" (now {renamed[key]})" if key in renamed else ": its image is gone"))

    tmp = PALETTES.with_suffix(".json.tmp")
    tmp.write_text(format_palettes(data))
    tmp.replace(PALETTES)  # atomic, so Quickshell never reads half a file

    # The active theme was renamed: switch to its new name.
    current_file = Path.home() / ".local/state/theme-switcher/current"
    try:
        current = current_file.read_text().strip()
    except OSError:
        current = ""
    if current in renamed:
        subprocess.run(["theme-switch", renamed[current]], stdin=subprocess.DEVNULL, check=False)
    for key, theme in made.items():
        print(f"{key}: {theme['mode']}, accent {theme['accent']}  (theme-switch {key})")
    if notify_new:
        for key in new:
            notify(f"New theme: {made[key]['name']}", "From its image in the themes folder. Pick it in the launcher's Themes tab.")
    return 0


def locked_main(argv):
    """main, one run at a time: the watcher and a manual run would otherwise
    both rewrite palettes.json and move files, and undo each other."""
    lock_path = Path(os.environ.get("XDG_RUNTIME_DIR", "/tmp")) / "theme-from-images.lock"
    with open(lock_path, "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)  # waits for a run already going
        return main(argv)


if __name__ == "__main__":
    sys.exit(locked_main(sys.argv[1:]))
