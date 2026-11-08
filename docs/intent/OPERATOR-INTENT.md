# Operator intent

Operator intent is recorded as PM summaries the operator approved; the verbatim record is kept outside the repo by the operator's choice (2026-11-08).

## Summary

- Crucible is a Debian/Ubuntu package, not a separate OS. A standalone OS is a possible later step (D-001).
- Isolated FOSS cells run AI agents without affecting the base OS or the user's files.
- The user decides what to keep from a cell.
- A grammar-check-style privacy filter suggests anonymization before anything reaches a model.
- The work aims to preserve system integrity, document progress, and collect analytics on agents in cells.
- It is meant to run on a laptop about three years old, without a dedicated GPU.
- The first user is the operator, on their own machines, reaching those machines from a phone and from older laptops over Tailscale (D-002).
- Agents may get read-only copies of files the operator approves per task, never the originals. Inputs pass the privacy filter, and copies cannot link back to the host. Escaping symlinks and hard links are not allowed (D-003, approved 2026-11-08).
