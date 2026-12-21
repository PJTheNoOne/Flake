# nix-ro: run nix commands against the store read-only, without the daemon.
#
# Made for Claude Code's bash sandbox, which can't open the nix-daemon socket.
# Nix opens /nix/var/nix/db directly in read-only mode instead. Anything that
# would write to the store (build, realise, add, gc, ...) fails with
# "Read-only file system", so this is also safe outside the sandbox.
#
#   nix-ro path-info -rsSh /run/current-system   # nix subcommand
#   nix-ro nix-store -q --tree /run/current-system   # or a legacy nix-* tool
#   nix-ro eval .#nixosConfigurations.HOST.config.networking.hostName
#
# A flake ref of "." or ".#attr" inside a git repo is evaluated from a
# snapshot of the working tree (tracked + untracked, not ignored), uncommitted
# changes included. Nix can't read the repo in place from inside the sandbox:
# the sandbox's placeholder files trip it up, and "path:" flakes need to be
# copied into the store first.

usage() {
  cat <<'EOF'
Usage: nix-ro NIX-SUBCOMMAND [ARGS...]
       nix-ro nix-store|nix-instantiate|... [ARGS...]

Runs nix against /nix/store read-only, without the nix-daemon. Writes fail.
"." / ".#attr" in a git repo evaluate a snapshot of the working tree.

  nix-ro path-info -rsSh /run/current-system
  nix-ro nix-store -q --tree /run/current-system
  nix-ro eval .#nixosConfigurations.HOST.config.networking.hostName
EOF
  exit "${1:-0}"
}

[ "$#" -eq 0 ] && usage 2
case "$1" in -h|--help) usage 0 ;; esac

export NIX_REMOTE='local?read-only=true'
# Empty flake-registry: skip fetching the global registry, which tries to
# register a GC root. The system registry (nixpkgs etc.) still applies.
NIX_CONFIG="${NIX_CONFIG:+$NIX_CONFIG
}extra-experimental-features = nix-command flakes read-only-local-store
flake-registry =
warn-dirty = false"
export NIX_CONFIG

snapshot=""
cleanup() { if [ -n "$snapshot" ]; then rm -rf -- "$snapshot"; fi; }
trap cleanup EXIT

# Copy the current git repo's working tree into a throwaway git repo, and set
# local_ref to the flake ref for the current directory inside it.
make_snapshot() {
  local top rel
  top="$(git rev-parse --show-toplevel)"
  rel="$(git rev-parse --show-prefix)"
  rel="${rel%/}"
  snapshot="$(mktemp -d "${TMPDIR:-/tmp}/nix-ro.XXXXXX")"
  # flake.lock files are copied even if git-ignored, so inputs stay pinned.
  {
    git -C "$top" ls-files -co --exclude-standard -z
    git -C "$top" ls-files -oi --exclude-standard -z -- flake.lock '*/flake.lock'
  } |
    while IFS= read -r -d '' f; do
      # Regular files and symlinks only: skips the sandbox's placeholder
      # device nodes and deleted-but-tracked files.
      if [ -L "$top/$f" ] || { [ -f "$top/$f" ] && [ ! -c "$top/$f" ]; }; then
        mkdir -p "$snapshot/$(dirname -- "$f")"
        cp -P -- "$top/$f" "$snapshot/$f"
      fi
    done
  git -C "$snapshot" init -q
  # --force: the copied .gitignore would otherwise hide flake.lock again.
  git -C "$snapshot" add -A --force
  git -C "$snapshot" -c user.name=nix-ro -c user.email=nix-ro@localhost \
    -c commit.gpgsign=false commit -q --no-verify -m snapshot
  local_ref="git+file://$snapshot${rel:+?dir=$rel}"
}

local_ref=""
args=()
for a in "$@"; do
  case "$a" in
    . | .\#*)
      if [ -z "$local_ref" ] && git rev-parse --show-toplevel >/dev/null 2>&1; then
        make_snapshot
      fi
      if [ -n "$local_ref" ]; then
        if [ "$a" = . ]; then a="$local_ref"; else a="$local_ref#${a#.#}"; fi
      fi
      ;;
  esac
  args+=("$a")
done

case "${args[0]}" in
  nix|nix-*) exec_cmd=("${args[@]}") ;;
  *) exec_cmd=(nix "${args[@]}") ;;
esac

# Not exec: the EXIT trap has to remove the snapshot afterwards.
"${exec_cmd[@]}"
