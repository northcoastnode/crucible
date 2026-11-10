# C-005 scan
`bin/crucible-scan <file|->` prints `line:col category <PLACEHOLDER>` and exits 1 if anything is found, 0 if clean.
`--accept-all` writes the redacted text to stdout and exits 0. Per-finding edit or override is TODO.
`--map-dir DIR` stores the placeholder map mode 0600 and deletes it on exit unless `--keep-map`. `--log PATH` or `CRUCIBLE_HOME/crucible.db` records category, count, and action only.
Terms come from `CRUCIBLE_TERMS` or `~/.config/crucible/private-terms`. Hook wiring into `bin/crucible` is TODO.
