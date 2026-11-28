# Usage examples

Run these from a clone of this repository (or use the installed command names
`sbx`, `qoder-sbx`, `claude-sbx`, `codebuddy-sbx`). All commands below are
copy-pasteable; `--dry-run` prints the assembled bwrap command without
executing it.

## Inspect before running

```sh
./claude-sbx.sh --dry-run
./qoder-sbx.sh --no-workspace --dry-run
./codebuddy-sbx.sh --bin ~/.local/bin/codebuddy --dry-run
```

## Bind an additional host directory

`--bind SRC[:DEST]` is a raw read-write bind. Use an absolute `DEST` when
`SRC` contains a colon. `-r` binds a host path at its original path.

```sh
./claude-sbx.sh --bind "$HOME/src/my-lib:/mnt/my-lib" --dry-run
./claude-sbx.sh -r "$HOME/shared-notes" --dry-run
```

## Isolated persistent state

`--state-dir` keeps settings, credentials and self-updates under `DIR/home`
instead of the real home directories. The sandbox home overlay also lives
there.

```sh
./claude-sbx.sh --state-dir "$HOME/sbx/project-a" --dry-run
./claude-sbx.sh --state-dir "$HOME/sbx/project-a" --install --dry-run
```

## Debug shell

`--shell` starts an interactive shell inside the sandbox instead of the CLI.
Use it to inspect what the CLI can see (`$HOME` is `/sbxhome`; the real host
home is invisible).

```sh
./qoder-sbx.sh --shell --no-net
./qoder-sbx.sh --shell --show ~/.ssh
```

## Custom wrapper

`examples/example-wrapper.sh` shows the minimal `SBX_*` contract. Copy it,
rename it, and add a matching line to `sbx.sh` if it should be reachable
through the dispatcher.

```sh
./examples/example-wrapper.sh --dry-run
```
