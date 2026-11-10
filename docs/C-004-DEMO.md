# C-004 demo slice

Throwaway slice: shortcuts here are not architecture.

`bin/crucible` runs one cell and then removes it.

```bash
bin/crucible run <script> --input <approved-dir> [--decide drop|keep|hold]
```

The cell is a throwaway directory started with `systemd-nspawn --private-network --register=no --property=MemoryMax=4G`. There is no host network and no resident daemon. This needs root. Incus is not used. When a static `busybox` is on the host, it is copied in and `/usr` is not mounted. Otherwise the host `/usr` stays bind-mounted read-only (`ro,nosuid,nodev`) so `sh` can run without downloading a rootfs. The cell mount tree is private (`mount --make-rprivate`). Cleanup unmounts that tree before `rm -rf --one-file-system` and refuses to delete if a mount remains.

Inputs are copied into a staging directory, then mounted at `/input` with `ro,nosuid,nodev`. A symlink, or a regular file with link count greater than 1, is rejected before that copy. The script runs with `sh`, with the working directory `/output`. It is not an AI.

Each file in `/output` is listed with its sha256. The prompt is `keep`, `drop`, or `hold`. Enter means drop. `--decide` applies one choice to every file, for tests.

Kept files are copied to `$CRUCIBLE_HOME/kept/<task>/` (default `~/crucible`). `CRUCIBLE_HOME` must be an absolute path with no symlink components, and not `/`, `/etc`, `/usr`, `/bin`, `/sbin`, `/lib*`, `/boot`, `/var`, `/home`, `/root`, or the home directory itself. It must sit inside a temporary directory, be empty, or already contain a `.crucible` marker. Under sudo the default home is refused. Held files are moved to `$CRUCIBLE_HOME/quarantine/<task>/`, which contains a file named `UNKNOWN`. A failed cell holds every output instead of dropping it. Dropped files are deleted. Steps are rows in `$CRUCIBLE_HOME/crucible.db`. Peak RAM is `memory.peak` in bytes. CPU time is the column `usage_usec` from `cpu.stat`; divide by 1000000 for seconds.

The cell, its mounts, and the staging directory are removed on exit, including after a failure. `privacy_filter` is a no-op stub.

## How to test

Clone or pull this branch.
Run `sudo tests/c-004/test-c004.sh` on a Debian or Ubuntu machine with systemd.
Paste the output back.
