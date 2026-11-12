# C-005 scan
`bin/crucible scan <file|->` prints `line:col category <PLACEHOLDER>`. Exit 1 while a finding is unresolved. Report mode does not rewrite. `--accept-all`, or `--decisions` lines `accept` / `edit TEXT` / `override`, resolves each finding. `crucible run` scans the staged input copy with this program before the cell starts. A missing scanner refuses the run.
`--map-dir DIR` must be an absolute, unsymlinked, user-owned directory that is not group- or world-writable. `scan.map` is written mode 0600 and deleted on exit and on SIGINT/SIGTERM. `--keep-map` leaves the plaintext; a crash or SIGKILL can also leave it. A stale `scan.map` is removed at startup with a warning.
`--log PATH` or a validated `CRUCIBLE_HOME/crucible.db` stores category, count, and action only.
Known gaps: partial IPv6, phone, and API-key coverage; Luhn can false-positive on 13-19 digit numbers; CRUCIBLE_HOME has a TOCTOU window between the check and use.
