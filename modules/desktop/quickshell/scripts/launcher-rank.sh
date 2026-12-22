# launcher-rank: ranking for the Quickshell launcher.
#
#   launcher-rank filter LIST QUERY [STORE]
#       Print the best rows of LIST (a provider's TSV output) for QUERY,
#       best first, at most 200. An empty QUERY prints rows in list order.
#
#       Order: by match quality (whole words in the title, then in the
#       search text, then fzf's scattered-letter matches); within that, rows
#       a provider gives a tier (column 6) group strictly by tier, lowest
#       first; within that, fzf's score. Rows picked before (in STORE, a fre
#       store) count as tier 0, and among equally good matches, more
#       recently and often picked rows win.
#
#   launcher-rank add STORE KEY [LIST]
#       Record that KEY was picked. With LIST, also rebuild LIST's sorted
#       cache now, so the next open doesn't wait for it.
#
# Rows are tab-separated: key, icon, title, subtitle, search-text [, tier].
# fzf matches against search-text only (column 5).

max_rows=200

usage() {
  echo "usage: launcher-rank filter LIST QUERY [STORE] | launcher-rank add STORE KEY [LIST]" >&2
  exit 2
}

# LIST, reordered: rows picked before first (in fre's order, tier set to 0),
# then by tier, then in list order. Lists can be large (hundreds of
# thousands of files), so this runs once per LIST/STORE change, not per
# keystroke: the result is cached next to LIST.
ordered_list() {
  local list="$1" store="$2"
  local ordered="$list.ordered"

  if [[ -f "$ordered" && "$ordered" -nt "$list" && ! ( -n "$store" && "$store" -nt "$ordered" ) ]]; then
    cat "$ordered"
    return
  fi

  # Temporary files are per process: the launcher can rank a list in the
  # foreground while its background relist rebuilds the same cache.
  local picked=/dev/null
  if [[ -n "$store" && -s "$store" ]]; then
    picked="$list.picked.$$"
    fre --store "$store" --sorted > "$picked"
  fi

  # Prefix each row with (tier, fre rank, list position), sort, drop them.
  awk -F'\t' -v OFS='\t' '
    FILENAME == ARGV[1] { rank[$0] = FNR; next }
    {
      picked = ($1 in rank)
      if (NF >= 6 && picked)
        $6 = 0
      tier = (NF >= 6) ? $6 : (picked ? 0 : 1)
      print tier, (picked ? rank[$1] : 0), FNR, $0
    }
  ' "$picked" "$list" |
    sort -t $'\t' -k1,1n -k2,2n -k3,3n |
    cut -f4- > "$ordered.tmp.$$"
  mv -f "$ordered.tmp.$$" "$ordered"
  [[ "$picked" == /dev/null ]] || rm -f "$picked"
  cat "$ordered"
}

case "${1:-}" in
  filter)
    [[ $# -ge 3 ]] || usage
    list="$2" query="$3" store="${4:-}"
    [[ -f "$list" ]] || exit 0

    if [[ -z "$query" ]]; then
      ordered_list "$list" "$store" | awk -v max="$max_rows" 'NR <= max'
    else
      # fzf finds and orders matches (it exits 1 when nothing matches; that
      # is not an error here). Matches are then grouped by quality, so that
      # strict tiers never lift a scattered-letter match above a real one:
      #   0  the title contains every search word
      #   1  the search text contains every search word
      #   2  only fzf's letters-in-order match
      # and within each quality by tier. sort -s keeps fzf's order within
      # a group; rows without a tier column all have tier "" (equal).
      { ordered_list "$list" "$store" |
          fzf --filter "$query" --delimiter $'\t' --nth 5 --tiebreak index || true; } |
        awk -F'\t' -v query="$query" '
          BEGIN {
            # Search words, minus fzf syntax: !negated words and "|" are
            # skipped, and the markers in '\''exact, ^prefix, suffix$ dropped.
            n = split(tolower(query), word, " ")
            for (i = 1; i <= n; i++) {
              w = word[i]
              if (w == "|" || substr(w, 1, 1) == "!")
                continue
              sub(/^[\047^]+/, "", w)
              sub(/\$$/, "", w)
              if (w != "")
                term[++terms] = w
            }
          }
          function has_all(text, i) {
            text = tolower(text)
            for (i = 1; i <= terms; i++)
              if (!index(text, term[i]))
                return 0
            return 1
          }
          { print (has_all($3) ? 0 : has_all($5) ? 1 : 2) "\t" $0 }
        ' |
        sort -s -t $'\t' -k1,1n -k7,7n |
        cut -f2- |
        awk -v max="$max_rows" 'NR <= max'
    fi
    ;;
  add)
    [[ $# -eq 3 || $# -eq 4 ]] || usage
    fre --store "$2" --add "$3"
    if [[ -n "${4:-}" && -f "$4" ]]; then
      ordered_list "$4" "$2" > /dev/null
    fi
    ;;
  *)
    usage
    ;;
esac
