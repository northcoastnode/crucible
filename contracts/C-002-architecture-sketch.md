# Contract C-002: Architecture sketch

Status: Approved by operator
Date: 2026-11-07
Budget: one small PR, documentation only, no trial-and-error loops, stop and report if stuck twice.
Depends on: C-001 (branch from main after C-001 is merged, or from c-001-groundwork if not yet merged; say which in the PR).

## Operator intent (summary)

See docs/intent/OPERATOR-INTENT.md. Summary, not a verbatim record: a Debian/Ubuntu package, not an OS; isolated FOSS cells; the user decides what to keep; a grammar-check-style privacy filter suggests anonymization before anything reaches a model; integrity, progress docs, and agent analytics; meant for a laptop about three years old without a dedicated GPU; keep the work small.

## Goal

One readable page describing how Crucible fits together, so future contracts share one picture. Design only, no code.

## Deliverables

`docs/ARCHITECTURE.md`, at most ~2 pages, containing:
1. Components, one short paragraph each: Controller (deterministic trusted core, systemd services, no AI), Cells/Embers (disposable workspaces), Privacy Filter (local prompt scanning and anonymizing suggestions), Harvest & Review pipeline (what the user chooses to keep, scanned and hashed), Record & Analytics (SQLite event log of what agents did), UI (local web UI reachable over Tailscale).
2. Trust boundaries: a short list of what crosses from cell to host and who approves it. Rule: only user-approved, hashed artifacts cross. Agents may get read-only, privacy-filtered copies of files the operator approves per task, never the originals, and copies can't link back to the host. Agents do not change the base OS directly.
3. Isolation tiers: light cells (Incus system containers or systemd-nspawn) for low-risk work; KVM VMs (libvirt) for running untrusted code. Mark this as a proposal, not a decision.
4. Candidate FOSS table: component, tool, why, status = "candidate, unverified". Tools: libvirt/KVM, Incus, nftables, cgroups v2, AppArmor, systemd, Btrfs snapshots (optional), Git, SQLite+FTS5, ripgrep, Presidio, spaCy, Semgrep, Gitleaks, ClamAV, Tailscale Serve, Cockpit (UI candidate or reference). Proposed by PM, not operator requirements.
5. Resource budget targets for a ~3-year-old laptop, no GPU: near-zero idle CPU, controller RAM target under 300 MB excluding cells. Mark as targets. Proposed by PM, not operator requirements.
6. Open questions list (max 8).
A simple mermaid diagram is welcome.

## Acceptance criteria

- File exists at docs/ARCHITECTURE.md and covers all six sections.
- Nothing is described as built, installed, or verified; tools are marked candidates.
- Does not contradict docs/intent/OPERATOR-INTENT.md or docs/decisions/DECISIONS.md. Any suggested change goes under "Proposed changes to intent" in the PR, not in the doc.
- No code, scripts, dependencies, or CI added. No secrets or personal details.
- Branch `c-002-architecture`, one PR, each criterion listed as pass/fail/unknown.

## May touch

docs/ARCHITECTURE.md, README.md (only to add a link to it)

## Must not touch

docs/intent/, docs/decisions/, contracts/, LICENSE
