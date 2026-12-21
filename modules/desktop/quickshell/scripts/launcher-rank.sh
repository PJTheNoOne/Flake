# launcher-rank: ranking for the Quickshell launcher.
#
#   launcher-rank filter LIST QUERY [STORE]
#       Print the rows of LIST (a provider's TSV output) that match QUERY,
#       best first. Rows are first put in frecency order from STORE (a fre
#       store), so among equally good fzf matches, recently used items win.
#       An empty QUERY prints every row in frecency order.
#
#   launcher-rank add STORE KEY
#       Record that KEY was picked.
#
# Rows are tab-separated: key, icon, title, subtitle, search-text.
# fzf matches against search-text only (column 5).

usage() {
  echo "usage: launcher-rank filter LIST QUERY [STORE] | launcher-rank add STORE KEY" >&2
  exit 2
}

# LIST's rows, with keys that are in STORE first, in fre's order.
frecency_order() {
  local list="$1" store="$2"

  if [[ -z "$store" || ! -s "$store" ]]; then
    cat "$list"
    return
  fi

  # Tag each row with (rank in fre, position in LIST), sort, drop the tags.
  awk -F'\t' '
    NR == FNR { rank[$0] = NR; next }
    { printf "%d\t%d\t%s\n", (($1 in rank) ? rank[$1] : 999999), FNR, $0 }
  ' <(fre --store "$store" --sorted) "$list" |
    sort -t $'\t' -k1,1n -k2,2n |
    cut -f3-
}

case "${1:-}" in
  filter)
    [[ $# -ge 3 ]] || usage
    list="$2" query="$3" store="${4:-}"
    [[ -f "$list" ]] || exit 0

    if [[ -z "$query" ]]; then
      frecency_order "$list" "$store"
    else
      # fzf exits 1 when nothing matches; that is not an error here.
      frecency_order "$list" "$store" |
        fzf --filter "$query" --delimiter $'\t' --nth 5 --tiebreak index || true
    fi
    ;;
  add)
    [[ $# -eq 3 ]] || usage
    fre --store "$2" --add "$3"
    ;;
  *)
    usage
    ;;
esac
