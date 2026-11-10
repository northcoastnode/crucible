# Contract C-003: Read-only hardware preflight script

Status: Approved by operator
Date: 2026-11-07
Budget: one small PR, one script plus a short doc, no trial-and-error loops, stop and report if stuck twice.

## Operator intent (summary)

Summary, not a verbatim record: Crucible should run on a laptop about three years old without a dedicated GPU, and it is a Debian/Ubuntu package rather than a separate OS. See docs/intent/OPERATOR-INTENT.md.

## Goal

A small script the operator can run on any of their machines to see whether it can host Crucible. It only reads; it changes nothing.

## Deliverables

1. `scripts/preflight.sh`: POSIX-friendly bash, no dependencies beyond coreutils and tools present on stock Ubuntu/Debian. Checks and prints PASS / WARN / FAIL / UNKNOWN for each:
   - OS is Ubuntu or Debian, and its version (from /etc/os-release)
   - Kernel version
   - CPU virtualization flags (vmx or svm in /proc/cpuinfo)
   - /dev/kvm exists and is accessible to the current user
   - CPU core count, total RAM, free disk space on / (WARN thresholds: under 4 cores, under 8 GB RAM, under 40 GB free; FAIL: under 2 cores, under 4 GB RAM, under 15 GB free). Proposed by PM, not operator requirements.
   - Filesystem type of / (note if Btrfs, which enables snapshots)
   - cgroups v2 in use
   - AppArmor enabled (if detectable without root, else UNKNOWN)
   - Whether libvirt, incus, nft, and tailscale commands are present (presence only). Proposed by PM, not operator requirements.
   Ends with a one-line overall verdict. Exit code 0 if no FAIL, 1 otherwise.
2. `docs/PREFLIGHT.md`: how to run it, what each check means, and that it is read-only.

## Hard rules

- Read-only: no sudo, no installs, no writes outside stdout, no network access, no changes to system settings.
- Never print hostnames, usernames, IPs, MAC addresses, or serial numbers.
- If a check can't be done without root, report UNKNOWN rather than escalating.

## Acceptance criteria

- `bash -n scripts/preflight.sh` passes and `shellcheck` reports no errors (report warnings).
- Running it in your environment produces output for every check; paste that output in the PR (mark it as your environment, not the operator's).
- A grep of the script shows no sudo, apt, curl, wget, rm, or redirects to files.
- Branch `c-003-preflight`, one PR, each criterion listed as pass/fail/unknown.

## May touch

scripts/preflight.sh, docs/PREFLIGHT.md

## Must not touch

docs/intent/, docs/decisions/, contracts/, LICENSE, anything else
