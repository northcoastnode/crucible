# Contract C-004: Smallest end-to-end demo slice

Throwaway slice: shortcuts here are not architecture.

Status: Approved by the operator on 2026-11-09 and implemented in this PR, pending operator test
Date: 2026-11-08
Budget: bin/crucible (or scripts/crucible), tests/c-004/, docs/C-004-DEMO.md, and this contract's Status, Budget, and May touch lines. Implemented in this PR, pending operator test.

## Operator's words (verbatim)

No verbatim operator text is stored in this repo (2026-11-08). This draft is a summary awaiting approval.

## Goal

Specify the smallest end-to-end demo of one throwaway cell. The demo is implemented in bin/crucible (PR #5), pending the operator's test.

## Deliverables

Once approved, a later change would provide the behavior below. The demo is implemented in bin/crucible (PR #5), pending the operator's test.

`crucible run <script> --input <approved-dir>` creates a throwaway cell with no network.

Both systemd-nspawn and Incus are proposed. This draft picks systemd-nspawn for the slice. It is already part of systemd on Debian and Ubuntu, it starts for one run, and it does not need a resident daemon. Incus would add a daemon for a demo that must end at zero idle cost. Incus stays a later proposal. This pick is a shortcut for the throwaway slice, not an architecture decision.

The cell gets read-only copies of the inputs. Symlinks and hard links are rejected. The copies are mounted ro,nosuid,nodev.

It runs a fixed script with no AI.

It lists the outputs with their sha256 and asks keep, drop, or hold for each. When stdin and stdout are a terminal and no --decision flag or file is given, it prompts for each output, and Enter means drop. When there is no terminal and no --decision, every output is held and that hold is logged. PM clarification, pending operator review: the no-terminal default is hold, not drop. Hold means UNKNOWN and is quarantined.

Kept files go to ~/crucible/kept/<task>/.

It logs one SQLite row per step, plus the cell's peak RAM and CPU-seconds from cgroup v2.

The cell is destroyed afterwards, with zero idle cost.

## Non-goals

AI, the privacy filter (stub hook only), UI, and phone access.

## Acceptance criteria

- After a run, the host and the original inputs are byte-identical.
- A symlink in the inputs is rejected.
- Dropped outputs leave no trace outside the log.
- It runs in 4 GB RAM with no GPU.

## May touch

bin/crucible (or scripts/crucible), tests/c-004/, docs/C-004-DEMO.md, contracts/C-004-demo-slice.md, and this contract's Status, Budget, and May touch lines.

## Must not touch

Do not treat these shortcuts as architecture. Do not edit docs/intent/, docs/decisions/, docs/ARCHITECTURE.md, or LICENSE for this draft.
