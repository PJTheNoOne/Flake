# launcher-files: launcher provider for files and folders under ~.
#
#   launcher-files list       one TSV row per file or folder:
#                               key (path), icon ("glyph:<kind>"), name,
#                               folder, search text (path under ~), tier
#                             Tiers rank strictly, so a match in tier 1
#                             always comes before one in tier 2:
#                               1  the common folders below, newest first
#                               2  the rest of ~, minus hidden and gitignored paths
#                               3  everything else: hidden and gitignored paths
#   launcher-files run PATH   open PATH in its default app (folders: file manager)
#   launcher-files alt PATH   show PATH selected in Nautilus

# Tier 1, relative to ~. Missing ones are skipped.
common=(Desktop Documents Downloads Music Pictures Videos nix)

list() {
  local roots=() dir
  for dir in "${common[@]}"; do
    [[ -d "$HOME/$dir" ]] && roots+=("$HOME/$dir")
  done

  # "tier <TAB> path" lines, folders ending in "/". A path can come up in
  # several tiers; the formatter below keeps its first (best) one.
  {
    if ((${#roots[@]})); then
      # Newest first: stat gives mtime and type, fd gives the paths.
      fd . "${roots[@]}" --exec-batch stat --printf '%Y\t%F\t%n\n' |
        sort -t $'\t' -k1,1nr |
        awk -F'\t' '{ print "1\t" $3 ($2 == "directory" ? "/" : "") }'
    fi
    fd . "$HOME" | sed 's/^/2\t/'
    fd . "$HOME" --hidden --no-ignore | sed 's/^/3\t/'
  } | LC_ALL=C awk -F'\t' -v OFS='\t' -v home="$HOME" '
    function kind(name, n, piece, ext) {
      n = split(name, piece, ".")
      if (n < 2)
        return "file"
      ext = tolower(piece[n])
      if (ext ~ /^(png|jpe?g|gif|webp|bmp|svg|tiff?|ico|avif|heic|kra|xcf|psd)$/) return "image"
      if (ext ~ /^(mp4|mkv|webm|mov|avi|m4v|flv|wmv)$/) return "video"
      if (ext ~ /^(mp3|flac|ogg|opus|wav|m4a|aac|wma)$/) return "audio"
      if (ext == "pdf") return "pdf"
      if (ext ~ /^(zip|tar|gz|tgz|xz|bz2|zst|7z|rar|iso|deb|rpm|appimage)$/) return "archive"
      if (ext ~ /^(nix|sh|bash|zsh|fish|py|js|mjs|ts|jsx|tsx|rs|go|c|h|cc|cpp|hpp|cs|java|kt|lua|qml|rb|php|html|css|scss|json|jsonc|yaml|yml|toml|kdl|xml|sql|zig|hs|el|vim)$/) return "code"
      if (ext ~ /^(txt|md|rst|org|log|conf|ini|cfg)$/) return "text"
      if (ext ~ /^(doc|docx|odt|rtf|epub|tex)$/) return "document"
      if (ext ~ /^(xls|xlsx|ods|csv|tsv)$/) return "spreadsheet"
      if (ext ~ /^(ppt|pptx|odp)$/) return "presentation"
      if (ext ~ /^(ttf|otf|woff2?)$/) return "font"
      if (ext ~ /^(stl|3mf|obj|step|stp|blend|fcstd|gcode)$/) return "model"
      return "file"
    }
    # Hundreds of thousands of rows: plain string functions only, no
    # backtracking regexes like sub(/.*\//, ...), which are several times slower.
    {
      tier = $1
      path = $2
      isdir = substr(path, length(path)) == "/"
      if (isdir)
        path = substr(path, 1, length(path) - 1)
      if (path in seen)
        next
      seen[path] = 1

      parts = split(path, part, "/")
      name = part[parts]
      folder = substr(path, 1, length(path) - length(name) - 1)
      if (index(folder, home) == 1)
        folder = "~" substr(folder, length(home) + 1)
      rel = substr(path, length(home) + 2)

      print path, "glyph:" (isdir ? "folder" : kind(name)), name (isdir ? "/" : ""), folder, rel, tier
    }
  '
}

case "${1:-}" in
  list)
    list
    ;;
  run)
    xdg-open "$2"
    ;;
  alt)
    nautilus --select "$2"
    ;;
  *)
    echo "usage: launcher-files list | launcher-files run PATH | launcher-files alt PATH" >&2
    exit 2
    ;;
esac
