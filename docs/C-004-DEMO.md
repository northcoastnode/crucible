# C-004 demo slice

Throwaway slice: shortcuts here are not architecture.

`bin/crucible` runs one cell and then removes it.

```bash
bin/crucible run <script> --input <approved-dir> [--decide drop|keep|hold]
```

The cell is a throwaway directory started with `systemd-nspawn --private-network --register=no`. There is no host network and no resident daemon. This needs root. Incus is not used.

Inputs are copied into a staging directory, then mounted at `/input` with `ro,nosuid,nodev`. A symlink, or a regular file with link count greater than 1, is rejected before that copy. The script runs with `sh`, with the working directory `/output`. It is not an AI.

Each file in `/output` is listed with its sha256. The prompt is `keep`, `drop`, or `hold`. Enter means drop. `--decide` applies one choice to every file, for tests.

Kept files are copied to `$CRUCIBLE_HOME/kept/<task>/` (default `~/crucible`). Under sudo the default home is refused, so set `CRUCIBLE_HOME`. Held files are moved to `$CRUCIBLE_HOME/quarantine/<task>/`, which contains a file named `UNKNOWN`. Dropped files are deleted. Steps are rows in `$CRUCIBLE_HOME/crucible.db`, including `memory.peak` and `cpu.stat` `usage_usec` when the cell's cgroup v2 scope exposes them.

The cell, its mounts, and the staging directory are removed on exit, including after a failure. `privacy_filter` is a no-op stub.

## How to test

Clone or pull this branch.
Run `sudo tests/c-004/test-c004.sh` on a Debian or Ubuntu machine with systemd.
Paste the output back.
