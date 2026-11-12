# C-004 demo slice

Throwaway slice: shortcuts here are not architecture.

`bin/crucible` runs one cell and then removes it.

```bash
bin/crucible run <script> --input <approved-dir> [--decide drop|keep|hold]
```

The cell is a throwaway directory started with `systemd-nspawn --private-network --register=no --bind-ro=/usr --property=MemoryMax=4G`. There is no host network and no resident daemon. This needs root. Incus is not used. When a static `busybox` is on the host, it is copied in. The cell root always contains an empty `usr/` directory and a regular `etc/os-release` copied from the host after resolving the symlink, mode `0444`. `systemd-nspawn` bind-mounts the host `/usr` read-only. There is no host-side `/usr` bind. The cell root is made private with `mount --make-rprivate` before the input bind, so that mount cannot propagate back to the host. Cleanup unmounts that tree before `rm -rf --one-file-system` and refuses to delete if a mount remains or if `findmnt` or mountinfo cannot be read.

Inputs are copied into a staging directory, then mounted at `/input` with `ro,nosuid,nodev`. A symlink, or a regular file with link count greater than 1, is rejected before that copy. The script runs with `sh`, with the working directory `/output`. It is not an AI.

Each file in `/output` is listed with its sha256. `--decision` or `--decide` sets one action for every file. `--decisions` is a file with one action per line. On a terminal, with neither of those, each output is prompted and Enter means hold. With no terminal and no decision, every output is held and that hold is logged. The log row is the action only.

Kept files are copied to `$CRUCIBLE_HOME/kept/<task>/` (default `~/crucible`). `CRUCIBLE_HOME` must already exist (`realpath -e`), be absolute, have no symlink or `..` component, and be owned by the invoking user (`SUDO_UID` when set). Paths under `/var` or `/home` are refused unless the directory is a temporary directory or already contains a `.crucible` marker. The default `~/crucible` is created on first use with that marker, owned by the user. Under sudo the default home is refused. Held files are moved to `$CRUCIBLE_HOME/quarantine/<task>/`, which contains a file named `UNKNOWN`. A failed cell holds every output instead of dropping it. Dropped files are deleted. Steps are rows in `$CRUCIBLE_HOME/crucible.db`. Peak RAM is `memory.peak` in bytes. CPU time is the column `usage_usec` from `cpu.stat`; divide by 1000000 for seconds.

The cell, its mounts, and the staging directory are removed on exit, including after a failure. `privacy_filter` is a no-op stub.

## How to test

Clone or pull this branch.
Run `sudo tests/c-004/test-c004.sh` on a Debian or Ubuntu machine with systemd.
Paste the output back.
