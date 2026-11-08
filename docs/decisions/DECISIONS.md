# Decisions

Append-only. Fields for each entry: ID, date, decision, reason, supersedes.

## D-001

- ID: D-001
- Date: 2026-11-07
- Decision: Ship as a Debian/Ubuntu package, not a separate OS; standalone OS is a possible later step
- Reason: none
- Supersedes: none

## D-002

- ID: D-002
- Date: 2026-11-07
- Decision: First user is the operator on their own machines, reaching them from a phone and older laptops over Tailscale
- Reason: none
- Supersedes: none

## D-003

- ID: D-003
- Date: 2026-11-08
- Decision: Agents may get read-only copies of files the operator approves per task, never the originals. Inputs pass the privacy filter, and copies cannot link back to the host (no escaping symlinks or hard links).
- Reason: Operator approved 2026-11-08
- Supersedes: none
