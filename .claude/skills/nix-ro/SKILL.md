---
name: nix-ro
description: How to run read-only nix commands (query /nix/store, path-info, why-depends, nix-store -q, derivation show, eval a flake or this repo's NixOS config) from inside Claude Code's bash sandbox. Use whenever you would run `nix`, `nix-store` or `nix-instantiate`, or when one fails with "cannot create Unix domain socket: Operation not permitted".
---

# Read-only nix in the sandbox: `nix-ro`

Plain `nix` fails in the sandbox ("cannot create Unix domain socket"): seccomp
blocks the nix-daemon socket, and `allowUnixSockets` does not help on Linux.
Prefix the command with `nix-ro` instead. It opens the store database directly,
read-only (`NIX_REMOTE='local?read-only=true'`), so no daemon is needed and
store writes fail.

Source: `packages/nix-ro/` in this repo, installed by `modules/features/dev/dev.nix`.

## Usage

The first argument is a `nix` subcommand, or a legacy `nix-*` tool:

```
nix-ro path-info -rSh /run/current-system       # closure size
nix-ro nix-store -q --references /run/current-system
nix-ro nix-store -q --tree /run/current-system
nix-ro why-depends /run/current-system nixpkgs#glibc
nix-ro derivation show /run/current-system
nix-ro eval nixpkgs#hello.version               # system registry still works
nix-ro eval .#nixosConfigurations.craftingtable.config.networking.hostName
nix-ro eval .#nixosConfigurations.craftingtable.config.home-manager.users.pj.home.packages --apply 'map (p: p.name)'
nix-ro flake show .
```

Hosts in this repo: `craftingtable`, `commandblock`.

## Things to know

- `.` and `.#attr` are evaluated from a throwaway git snapshot of the working
  tree (tracked + untracked, not ignored, plus `flake.lock` even though this
  repo git-ignores it), so uncommitted edits count, and untracked files are
  seen even though git flakes normally skip them. Don't
  pass `path:.` or `git+file://$PWD` yourself: the sandbox's placeholder files
  and `path:`'s copy into the store both break them.
- Evaluating option values is fine, and a good way to check a config change,
  e.g. `.#nixosConfigurations.HOST.config.services.foo.enable`, or package
  names: `...config.environment.systemPackages --apply 'map (p: p.name)'`.
- Anything that needs a derivation that isn't in the store yet fails, because
  the `.drv` file can't be written: `toplevel.outPath`/`drvPath` after a config
  change, `.outPath` of a new or changed package. Seeing
  `opening lock file "/nix/store/...drv.lock": Read-only file system` therefore
  doesn't mean the config is broken; evaluate narrower options instead.
- Anything that writes to the store fails with "Read-only file system": builds,
  `--dry-run` builds of things not already present, `nix-store --add`,
  `nix shell`/`nix run` of uncached packages. Don't retry these unsandboxed.
  Tell the user to run them (e.g. `nixos-rebuild`) themselves.
- Not every write fails loudly: `nix-ro store gc` reports "0 store paths
  deleted" instead of an error.
- The global flake registry is turned off (it would write a GC root), so only
  names in the system registry, like `nixpkgs`, resolve.
- "Added input ..." / "updating lock file" output means the snapshot is
  missing `flake.lock` and inputs are being re-resolved: a bug in `nix-ro`.
- If `nix-ro` is not found, the system hasn't been rebuilt since it was added.
  Run the script directly: `bash packages/nix-ro/nix-ro.sh ARGS...`
